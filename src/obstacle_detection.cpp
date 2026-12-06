
#include "obstacle_detection.h"
#include <cmath>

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

    // CRITICAL: below 50 cm, release above 70 cm
    const float criticalLimit =
        (previousRisk == RiskLevel::CRITICAL) ? 70.0f : 50.0f;

    if (distanceCm < criticalLimit || criticalTTC) {
        return RiskLevel::CRITICAL;
    }

    // DANGER: below 100 cm, release above 120 cm
    const float dangerLimit =
        (previousRisk == RiskLevel::DANGER ||
         previousRisk == RiskLevel::CRITICAL) ? 120.0f : 100.0f;

    if (distanceCm < dangerLimit || dangerTTC) {
        return RiskLevel::DANGER;
    }

    // WARNING: below 200 cm, release above 220 cm
    const float warningLimit =
        (previousRisk == RiskLevel::WARNING ||
         previousRisk == RiskLevel::DANGER ||
         previousRisk == RiskLevel::CRITICAL) ? 220.0f : 200.0f;

    if (distanceCm < warningLimit) {
        return RiskLevel::WARNING;
    }

    return RiskLevel::SAFE;
}
