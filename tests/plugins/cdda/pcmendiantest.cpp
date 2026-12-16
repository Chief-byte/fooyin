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

#include <gtest/gtest.h>

#include <cmath>
#include <cstring>

using namespace Qt::StringLiterals;

namespace Fooyin::Cdda {
namespace {
constexpr double Pi       = 3.14159265358979323846;
constexpr int TestSectors = 8;

QByteArray sinePcm(int firstSector, int count, bool byteSwapped)
{
    QByteArray pcm(static_cast<qsizetype>(count) * BytesPerSector, Qt::Uninitialized);
    char* out = pcm.data();

    for(int sector{firstSector}; sector < firstSector + count; ++sector) {
        for(int frame{0}; frame < FramesPerSector; ++frame) {
            const auto absoluteFrame = (static_cast<uint64_t>(sector) * FramesPerSector) + static_cast<uint64_t>(frame);
            const auto value         = static_cast<int16_t>(
                std::lround(12000.0 * std::sin(2.0 * Pi * 440.0 * static_cast<double>(absoluteFrame) / 44100.0)));
            for(int channel{0}; channel < 2; ++channel) {
                std::memcpy(out, &value, sizeof(value));
                out += sizeof(value);
            }
        }
    }

    if(byteSwapped) {
        swapPcmBytes(pcm);
    }
    return pcm;
}

CdToc testToc()
{
    return {.firstTrackNumber = 1,
            .lastTrackNumber  = 2,
            .leadoutSector    = 300,
            .tracks           = {{.number = 1, .firstSector = 0, .endSectorExclusive = 150, .isAudio = true},
                                 {.number = 2, .firstSector = 150, .endSectorExclusive = 300, .isAudio = true}}};
}

class SineSession : public CdDriveSession
{
public:
    explicit SineSession(bool byteSwapped)
        : m_byteSwapped{byteSwapped}
    { }

    std::expected<CdToc, CdError> readToc() override
    {
        return testToc();
    }

    std::expected<CdSectorRead, CdError> readAudioSectors(int firstSector, int count) override
    {
        if(m_cancelled) {
            return std::unexpected{
                CdError{.code = CdDriveError::Cancelled, .message = u"Cancelled"_s, .platformCode = 0}};
        }
        m_reads.emplace_back(firstSector, count);
        return CdSectorRead{.pcm = sinePcm(firstSector, count, m_byteSwapped), .sectorsRead = count};
    }

    void cancel() override
    {
        m_cancelled = true;
    }

    bool m_byteSwapped{false};
    bool m_cancelled{false};
    std::vector<std::pair<int, int>> m_reads;
};

class SilentSession : public SineSession
{
public:
    SilentSession()
        : SineSession{false}
    { }

    std::expected<CdSectorRead, CdError> readAudioSectors(int /*firstSector*/, int count) override
    {
        return CdSectorRead{.pcm         = QByteArray(static_cast<qsizetype>(count) * BytesPerSector, '\0'),
                            .sectorsRead = count};
    }
};
} // namespace

TEST(PcmEndianTest, DetectsCorrectByteOrderForNativeAndSwappedPcm)
{
    const QByteArray native = sinePcm(0, TestSectors, false);
    QByteArray swapped      = native;
    swapPcmBytes(swapped);

    const auto nativeAnalysis = analysePcmEndianness(native);
    ASSERT_TRUE(nativeAnalysis.hasSignal());
    EXPECT_EQ(PcmEndianness::Native, preferredPcmEndianness(nativeAnalysis));

    const auto swappedAnalysis = analysePcmEndianness(swapped);
    ASSERT_TRUE(swappedAnalysis.hasSignal());
    EXPECT_EQ(PcmEndianness::ByteSwapped, preferredPcmEndianness(swappedAnalysis));

    EXPECT_LT(nativeAnalysis.nativeDifference, nativeAnalysis.swappedDifference);
    EXPECT_LT(swappedAnalysis.swappedDifference, swappedAnalysis.nativeDifference);
}

TEST(PcmEndianTest, TreatsSilenceAsAmbiguous)
{
    const QByteArray silence(static_cast<qsizetype>(TestSectors) * BytesPerSector, '\0');
    const auto analysis = analysePcmEndianness(silence);
    EXPECT_FALSE(analysis.hasSignal());
    EXPECT_FALSE(preferredPcmEndianness(analysis).has_value());
}

TEST(PcmEndianTest, SwapsEverySamplePairInPlace)
{
    QByteArray data("\x01\x02\x03\x04\x05", 5);
    swapPcmBytes(data);
    EXPECT_EQ(QByteArray("\x02\x01\x04\x03\x05", 5), data);
    swapPcmBytes(data);
    EXPECT_EQ(QByteArray("\x01\x02\x03\x04\x05", 5), data);
}

TEST(PcmEndianTest, ProbesDiscAndDetectsSwappedContent)
{
    const CdToc toc = testToc();

    SineSession nativeSession{false};
    const auto native = detectDiscPcmEndianness(nativeSession, toc);
    ASSERT_TRUE(native.confident);
    EXPECT_EQ(PcmEndianness::Native, native.endianness);

    SineSession swappedSession{true};
    const auto swapped = detectDiscPcmEndianness(swappedSession, toc);
    ASSERT_TRUE(swapped.confident);
    EXPECT_EQ(PcmEndianness::ByteSwapped, swapped.endianness);
    ASSERT_FALSE(swappedSession.m_reads.empty());
    for(const auto& [sector, count] : swappedSession.m_reads) {
        EXPECT_GE(sector, 0);
        EXPECT_GT(count, 0);
        EXPECT_LE(count, 16);
    }
}

TEST(PcmEndianTest, SilentDiscProbeIsNotConfident)
{
    SilentSession session;
    const auto result = detectDiscPcmEndianness(session, testToc());
    EXPECT_FALSE(result.confident);
    EXPECT_EQ(PcmEndianness::Native, result.endianness);
}
} // namespace Fooyin::Cdda
