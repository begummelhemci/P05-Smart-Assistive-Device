
#include "obstacle_detection.h"
#include <cmath>

namespace {
struct LimitsCm { float enter, exit; };
#if defined(P05_BENCH) && P05_BENCH
constexpr LimitsCm warning{80, 90}, danger{50, 60}, critical{25, 35};
#else
constexpr LimitsCm warning{400, 400}, danger{100, 100}, critical{20, 20};
#endif
}

RiskLevel ttcRisk(float seconds) {
    if (!std::isfinite(seconds) || seconds < 0.0f) return RiskLevel::SAFE;
    if (seconds < 1.0f) return RiskLevel::CRITICAL;
    if (seconds < 2.0f) return RiskLevel::DANGER;
    return RiskLevel::SAFE;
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

    const auto approach = ttcRisk(ttcSeconds);

#if defined(P05_BENCH) && P05_BENCH
    const float criticalLimit = previousRisk == RiskLevel::CRITICAL
        ? critical.exit : critical.enter;
    if (distanceCm < criticalLimit || approach == RiskLevel::CRITICAL)
        return RiskLevel::CRITICAL;
    const float dangerLimit = previousRisk == RiskLevel::DANGER ||
        previousRisk == RiskLevel::CRITICAL ? danger.exit : danger.enter;
    if (distanceCm < dangerLimit || approach == RiskLevel::DANGER)
        return RiskLevel::DANGER;
    const float warningLimit = previousRisk == RiskLevel::WARNING ||
        previousRisk == RiskLevel::DANGER || previousRisk == RiskLevel::CRITICAL
            ? warning.exit : warning.enter;
    if (distanceCm < warningLimit) return RiskLevel::WARNING;
    return RiskLevel::SAFE;
#else
    if (distanceCm <= critical.enter || approach == RiskLevel::CRITICAL) {
        return RiskLevel::CRITICAL;
    }

    const float dangerLimit = previousRisk == RiskLevel::DANGER ||
        previousRisk == RiskLevel::CRITICAL ? danger.exit : danger.enter;
    if ((distanceCm > critical.enter && distanceCm <= dangerLimit) ||
        approach == RiskLevel::DANGER) {
        return RiskLevel::DANGER;
    }

    const float warningLimit = previousRisk == RiskLevel::WARNING ||
        previousRisk == RiskLevel::DANGER || previousRisk == RiskLevel::CRITICAL
            ? warning.exit : warning.enter;
    if (distanceCm > danger.enter && distanceCm <= warningLimit)
        return RiskLevel::WARNING;

    return RiskLevel::SAFE;
#endif
}
