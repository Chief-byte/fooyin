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

#pragma once

#include <QByteArray>

#include <cstdint>
#include <functional>
#include <optional>

namespace Fooyin::Cdda {
class CdDriveSession;
struct CdToc;

enum class PcmEndianness : uint8_t
{
    Native = 0,
    ByteSwapped,
};

struct PcmEndianAnalysis
{
    double nativeDifference{0.0};
    double swappedDifference{0.0};
    double signalEnergy{0.0};
    uint64_t frames{0};

    [[nodiscard]] bool hasSignal() const;
};

//! Measures waveform smoothness under native and byte-swapped interpretation.
[[nodiscard]] PcmEndianAnalysis analysePcmEndianness(const QByteArray& pcm);

//! Swaps each 16-bit sample in place.
void swapPcmBytes(QByteArray& pcm) noexcept;

//! Returns nullopt when the buffer is silent or the byte order is ambiguous.
[[nodiscard]] std::optional<PcmEndianness> preferredPcmEndianness(const PcmEndianAnalysis& analysis);

//! Returns the FOOYIN_CDDA_PCM_ENDIAN override (auto, native/le, swap/be), if set.
[[nodiscard]] std::optional<PcmEndianness> pcmEndiannessOverride();

struct PcmEndianDetection
{
    PcmEndianness endianness{PcmEndianness::Native};
    bool confident{false};
    PcmEndianAnalysis analysis;
};

/*! Probes non-silent windows across the audio tracks of a disc before playback.
 *  This detects byte-swapped CD-DA content (for example, discs burnt with the
 *  wrong sample byte order) as well as drives that return big-endian PCM.
 */
[[nodiscard]] PcmEndianDetection detectDiscPcmEndianness(CdDriveSession& session, const CdToc& toc,
                                                         const std::function<bool()>& shouldCancel = {});
} // namespace Fooyin::Cdda
