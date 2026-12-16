/*
 * Fooyin
 * Copyright © 2026, Luke Taylor <luket@pm.me>
 *
 * Fooyin is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * Fooyin is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with Fooyin.  If not, see <http://www.gnu.org/licenses/>.
 *
 */

#include "pcmendian.h"

#include "drive/cddrivebackend.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <vector>

namespace Fooyin::Cdda {
namespace {
constexpr int BytesPerPcmFrame       = 4;
constexpr int ProbeSectorsPerWindow  = 8;
constexpr int MaximumProbeWindows    = 12;
constexpr int MinimumFrames          = 256;
constexpr double MinimumSignalEnergy = 2.0;
constexpr double MinimumConfidence   = 1.2;
constexpr double StrongConfidence    = 3.0;
constexpr std::array Fractions{0.5, 0.25, 0.75};

int16_t readNative(const char* data)
{
    int16_t value{};
    std::memcpy(&value, data, sizeof(value));
    return value;
}

int16_t readSwapped(const char* data)
{
    uint16_t value{};
    std::memcpy(&value, data, sizeof(value));
    value = static_cast<uint16_t>((value >> 8U) | (value << 8U));
    int16_t result{};
    std::memcpy(&result, &value, sizeof(result));
    return result;
}

double confidenceRatio(const PcmEndianAnalysis& analysis)
{
    const double lower = std::min(analysis.nativeDifference, analysis.swappedDifference);
    const double upper = std::max(analysis.nativeDifference, analysis.swappedDifference);
    if(lower <= 0.0) {
        return upper > 0.0 ? std::numeric_limits<double>::infinity() : 0.0;
    }
    return upper / lower;
}

void addAnalysis(PcmEndianAnalysis& total, const PcmEndianAnalysis& window)
{
    total.nativeDifference += window.nativeDifference;
    total.swappedDifference += window.swappedDifference;
    total.signalEnergy += window.signalEnergy;
    total.frames += window.frames;
}
} // namespace

bool PcmEndianAnalysis::hasSignal() const
{
    return frames >= MinimumFrames && frames > 0
        && signalEnergy / (static_cast<double>(frames) * 2.0) >= MinimumSignalEnergy;
}

PcmEndianAnalysis analysePcmEndianness(const QByteArray& pcm)
{
    PcmEndianAnalysis analysis;
    const auto samples = static_cast<qsizetype>(pcm.size() / static_cast<qsizetype>(sizeof(int16_t)));
    if(samples < 4) {
        return analysis;
    }
    analysis.frames = static_cast<uint64_t>(samples / 2);

    const char* data = pcm.constData();
    int16_t previousNative[2]{readNative(data), readNative(data + 2)};
    int16_t previousSwapped[2]{readSwapped(data), readSwapped(data + 2)};
    analysis.signalEnergy
        = std::abs(static_cast<int>(previousNative[0])) + std::abs(static_cast<int>(previousNative[1]));

    for(qsizetype sample = 2; sample < samples; ++sample) {
        const qsizetype byteOffset = sample * static_cast<qsizetype>(sizeof(int16_t));
        const int16_t native       = readNative(data + byteOffset);
        const int16_t swapped      = readSwapped(data + byteOffset);
        const int channel          = static_cast<int>(sample % 2);

        analysis.nativeDifference
            += std::abs(static_cast<int>(native) - static_cast<int>(previousNative[channel]));
        analysis.swappedDifference
            += std::abs(static_cast<int>(swapped) - static_cast<int>(previousSwapped[channel]));
        analysis.signalEnergy += std::abs(static_cast<int>(native));

        previousNative[channel]  = native;
        previousSwapped[channel] = swapped;
    }

    return analysis;
}

void swapPcmBytes(QByteArray& pcm) noexcept
{
    char* data = pcm.data();
    const auto size = pcm.size();
    for(qsizetype index = 0; index + 1 < size; index += 2) {
        std::swap(data[index], data[index + 1]);
    }
}

std::optional<PcmEndianness> preferredPcmEndianness(const PcmEndianAnalysis& analysis)
{
    if(!analysis.hasSignal()) {
        return {};
    }
    if(analysis.nativeDifference == analysis.swappedDifference) {
        return {};
    }
    if(analysis.nativeDifference > 0.0 && analysis.swappedDifference > 0.0
       && confidenceRatio(analysis) < MinimumConfidence) {
        return {};
    }
    return analysis.swappedDifference < analysis.nativeDifference ? PcmEndianness::ByteSwapped
                                                                 : PcmEndianness::Native;
}

std::optional<PcmEndianness> pcmEndiannessOverride()
{
    const QByteArray value = qgetenv("FOOYIN_CDDA_PCM_ENDIAN").trimmed().toLower();
    if(value.isEmpty() || value == "auto") {
        return {};
    }
    if(value == "native" || value == "le" || value == "little") {
        return PcmEndianness::Native;
    }
    if(value == "swap" || value == "swapped" || value == "be" || value == "big") {
        return PcmEndianness::ByteSwapped;
    }
    return {};
}

PcmEndianDetection detectDiscPcmEndianness(CdDriveSession& session, const CdToc& toc,
                                           const std::function<bool()>& shouldCancel)
{
    PcmEndianDetection result;
    if(const auto overrideValue = pcmEndiannessOverride()) {
        result.endianness = *overrideValue;
        result.confident  = true;
        return result;
    }

    struct ProbeWindow
    {
        int sector;
        int sectors;
    };

    std::vector<ProbeWindow> windows;
    windows.reserve(8);

    for(const CdTocTrack& track : toc.tracks) {
        if(!track.isAudio) {
            continue;
        }
        const int length = track.endSectorExclusive - track.firstSector;
        if(length <= 0) {
            continue;
        }
        const int sectors = std::min(length, ProbeSectorsPerWindow);
        for(const double fraction : Fractions) {
            if(static_cast<int>(windows.size()) >= MaximumProbeWindows) {
                break;
            }
            const int sector
                = track.firstSector + static_cast<int>(static_cast<double>(length - sectors) * fraction);
            const bool duplicate = std::ranges::any_of(windows, [sector](const ProbeWindow& window) {
                return window.sector == sector;
            });
            if(!duplicate) {
                windows.push_back({.sector = sector, .sectors = sectors});
            }
        }
        if(static_cast<int>(windows.size()) >= MaximumProbeWindows) {
            break;
        }
    }

    PcmEndianAnalysis totals;
    int signalWindows{0};

    for(const ProbeWindow& window : windows) {
        if(shouldCancel && shouldCancel()) {
            break;
        }

        auto read = session.readAudioSectors(window.sector, window.sectors);
        if(!read || read->sectorsRead <= 0 || read->pcm.isEmpty()) {
            continue;
        }
        if(shouldCancel && shouldCancel()) {
            break;
        }

        const PcmEndianAnalysis analysis = analysePcmEndianness(read->pcm);
        if(!analysis.hasSignal()) {
            continue;
        }

        addAnalysis(totals, analysis);
        ++signalWindows;

        const auto preferred = preferredPcmEndianness(totals);
        if(preferred && (signalWindows >= 2 || confidenceRatio(totals) >= StrongConfidence)) {
            result.endianness = *preferred;
            result.confident  = true;
            result.analysis   = totals;
            return result;
        }
    }

    if(const auto preferred = preferredPcmEndianness(totals)) {
        result.endianness = *preferred;
        result.confident  = true;
    }
    result.analysis = totals;
    return result;
}
} // namespace Fooyin::Cdda
