
#include "warning_system.h"

WarningOutput getWarningOutput(RiskLevel riskLevel)
{
  WarningOutput output = {false, false};

  switch (riskLevel)
  {
  case RiskLevel::SAFE:
    break;

  case RiskLevel::WARNING:
    output.vibrationAlert = true;
    break;

  case RiskLevel::DANGER:
    output.soundAlert = true;
    output.vibrationAlert = true;
    break;

  case RiskLevel::CRITICAL:
    output.soundAlert = true;
    output.vibrationAlert = true;
    break;

  case RiskLevel::UNRELIABLE:
    break;
  }

  return output;
}
