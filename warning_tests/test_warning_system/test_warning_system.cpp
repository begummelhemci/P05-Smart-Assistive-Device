
#include "warning_system.h"
#include <iostream>

int passedTests = 0;
int failedTests = 0;

void checkTest(
    const char *name,
    RiskLevel risk,
    bool expectedSound,
    bool expectedVibration)
{
  WarningOutput output = getWarningOutput(risk);

  if (output.soundAlert == expectedSound &&
      output.vibrationAlert == expectedVibration)
  {
    std::cout << "PASSED: " << name << std::endl;
    passedTests++;
  }
  else
  {
    std::cerr << "FAILED: " << name << std::endl;
    failedTests++;
  }
}

int main()
{
  checkTest("Safe - No alerts",
            RiskLevel::SAFE, false, false);

  checkTest("Warning - Buzzer managed by distance controller",
            RiskLevel::WARNING, false, false);

  checkTest("Danger - Sound and vibration",
            RiskLevel::DANGER, true, true);

  checkTest("Critical - Sound and vibration",
            RiskLevel::CRITICAL, true, true);

  checkTest("Unreliable - No alerts",
            RiskLevel::UNRELIABLE, false, false);

  std::cout << "\n------------------------" << std::endl;
  std::cout << "Passed: " << passedTests << std::endl;
  std::cout << "Failed: " << failedTests << std::endl;
  std::cout << "------------------------" << std::endl;

  if (failedTests == 0)
  {
    std::cout << "All tests passed!" << std::endl;
    return 0;
  }

  std::cout << "Some tests failed!" << std::endl;
  return 1;
}
