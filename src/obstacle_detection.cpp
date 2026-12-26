
#include "obstacle_detection.h"
#include <cmath>

namespace {
struct LimitsCm { float enter, exit; };
#if defined(P05_BENCH) && P05_BENCH
constexpr LimitsCm warning{80, 90}, danger{50, 60}, critical{25, 35};
#else
constexpr LimitsCm warning{150, 170}, danger{100, 120}, critical{50, 70};
#endif
}

RiskLevel detectObstacle(
    float distanceCm,
    float ttcSeconds,
    bool measurementValid,
    RiskLevel previousRisk
) {
    // Check measurement validity
    if (!measurementValid || !std::isfinite(distanceCm) ||
        distanceCm < 0.0f) {
        return RiskLevel::UNRELIABLE;
    }

    // Check TTC conditions
    const bool criticalTTC =
        std::isfinite(ttcSeconds) &&
        ttcSeconds >= 0.0f &&
        ttcSeconds < 1.0f;

    const bool dangerTTC =
        std::isfinite(ttcSeconds) &&
        ttcSeconds >= 0.0f &&
        ttcSeconds < 2.0f;

    // Enter strictly below the threshold and release at the exit distance.
    const float criticalLimit =
        (previousRisk == RiskLevel::CRITICAL) ? critical.exit : critical.enter;

    if (distanceCm < criticalLimit || criticalTTC) {
        return RiskLevel::CRITICAL;
    }

    const float dangerLimit =
        (previousRisk == RiskLevel::DANGER ||
         previousRisk == RiskLevel::CRITICAL) ? danger.exit : danger.enter;

    if (distanceCm < dangerLimit || dangerTTC) {
        return RiskLevel::DANGER;
    }

    const float warningLimit =
        (previousRisk == RiskLevel::WARNING ||
         previousRisk == RiskLevel::DANGER ||
         previousRisk == RiskLevel::CRITICAL) ? warning.exit : warning.enter;

    if (distanceCm < warningLimit) {
        return RiskLevel::WARNING;
    }

    return RiskLevel::SAFE;
}
