
#pragma once

#include "obstacle_detection.h"

struct WarningOutput
{
  bool soundAlert;
  bool vibrationAlert;
};

WarningOutput getWarningOutput(RiskLevel riskLevel);
