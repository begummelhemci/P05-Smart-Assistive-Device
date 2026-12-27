
#pragma once

enum class RiskLevel {
    SAFE = 0,
    WARNING = 1,
    DANGER = 2,
    CRITICAL = 3,
    UNRELIABLE = 4
};

RiskLevel ttcRisk(float ttcSeconds);

RiskLevel detectObstacle(
    float distanceCm,
    float ttcSeconds,
    bool measurementValid,
    RiskLevel previousRisk
);
