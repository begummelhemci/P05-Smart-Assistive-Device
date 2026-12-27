#pragma once
#include <cmath>
#include <stdint.h>
#include "hardware_config.h"

namespace Battery {
// Input in calibrated ADC millivolts, output in pack volts.
template<class ReadMillivolts>
float measure(bool enabled, ReadMillivolts readMv) {
    if (!enabled) return NAN;
    constexpr unsigned count = 8;
    uint32_t total = 0;
    for (unsigned i = 0; i < count; ++i) {
        const uint32_t mv = readMv();
        if (mv == 0 || mv >= 3100) return NAN;
        total += mv;
    }
    const float volts = total * Hardware::divider * Hardware::calibrationGain /
                        (count * 1000.0f);
    return volts >= Hardware::minV && volts <= Hardware::maxV ? volts : NAN;
}
}
