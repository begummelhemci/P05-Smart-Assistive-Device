
#include "obstacle_detection.h"
#include <cmath>
#include <iostream>
#include <limits>

int passedTests = 0;
int failedTests = 0;

void checkTest(
    const char* name,
    float distance,
    float ttc,
    bool valid,
    RiskLevel previous,
    RiskLevel expected
) {
    RiskLevel actual = detectObstacle(
        distance, ttc, valid, previous
    );

    if (actual == expected) {
        std::cout << "PASSED: " << name << std::endl;
        passedTests++;
    } else {
        std::cerr << "FAILED: " << name
                  << " | Expected: " << static_cast<int>(expected)
                  << " | Actual: " << static_cast<int>(actual)
                  << std::endl;
        failedTests++;
    }
}

int main() {
    const RiskLevel safe = RiskLevel::SAFE;

#if defined(P05_BENCH) && P05_BENCH
    checkTest("Bench warning entry", 79.9f, 5, true, safe, RiskLevel::WARNING);
    checkTest("Bench warning boundary", 80, 5, true, safe, RiskLevel::SAFE);
    checkTest("Bench danger entry", 49.9f, 5, true, safe, RiskLevel::DANGER);
    checkTest("Bench critical entry", 24.9f, 5, true, safe, RiskLevel::CRITICAL);
    checkTest("Bench hysteresis warning hold", 85, 5, true,
              RiskLevel::WARNING, RiskLevel::WARNING);
    checkTest("Bench hysteresis warning release", 90, 5, true,
              RiskLevel::WARNING, RiskLevel::SAFE);
    checkTest("Bench TTC danger", 250, 1.5f, true, safe, RiskLevel::DANGER);
    checkTest("Bench TTC critical", 250, 0.9f, true, safe, RiskLevel::CRITICAL);
    checkTest("Bench invalid remains unreliable", NAN, 5, true,
              safe, RiskLevel::UNRELIABLE);
    std::cout << "Passed: " << passedTests << "\nFailed: " << failedTests << '\n';
    return failedTests == 0 ? 0 : 1;
#else
    const float nanValue =
        std::numeric_limits<float>::quiet_NaN();

    const float infinity =
        std::numeric_limits<float>::infinity();

    // 1. BASIC DISTANCE TESTS

    checkTest("Warning at 250 cm", 250, 5, true,
              safe, RiskLevel::WARNING);

    checkTest("Warning just below 150 cm", 149.9f, 4, true,
              safe, RiskLevel::WARNING);

    checkTest("Danger distance", 80, 3, true,
              safe, RiskLevel::DANGER);

    checkTest("Danger above 20 cm", 30, 2, true,
              safe, RiskLevel::DANGER);

    // 2. TTC TESTS

    checkTest("Danger TTC", 150, 1.5, true,
              safe, RiskLevel::DANGER);

    checkTest("Critical TTC", 120, 0.7, true,
              safe, RiskLevel::CRITICAL);

    // 3. INVALID MEASUREMENT TEST

    checkTest("Invalid measurement", -1, 3, false,
              safe, RiskLevel::UNRELIABLE);

    // 4. HYSTERESIS HOLDING TESTS

    checkTest("Critical releases above 20 cm", 60, 3, true,
              RiskLevel::CRITICAL, RiskLevel::DANGER);

    checkTest("Danger releases above 100 cm", 110, 3, true,
              RiskLevel::DANGER, RiskLevel::WARNING);

    checkTest("Warning held just below 170 cm", 169.9f, 3, true,
              RiskLevel::WARNING, RiskLevel::WARNING);

    checkTest("Warning held at 150 cm", 150, 3, true,
              RiskLevel::WARNING, RiskLevel::WARNING);

    checkTest("Danger drops to warning in hysteresis band", 160, 3, true,
              RiskLevel::DANGER, RiskLevel::WARNING);

    checkTest("Critical drops to warning in hysteresis band", 160, 3, true,
              RiskLevel::CRITICAL, RiskLevel::WARNING);

    // 5. DISTANCE BOUNDARY TESTS

    checkTest("Exactly 50 cm", 50, 5, true,
              safe, RiskLevel::DANGER);

    checkTest("Exactly 100 cm", 100, 5, true,
              safe, RiskLevel::DANGER);

    checkTest("Exactly 150 cm", 150, 5, true,
              safe, RiskLevel::WARNING);

    // 6. TTC BOUNDARY TESTS

    checkTest("Exactly 1 second TTC", 150, 1, true,
              safe, RiskLevel::DANGER);

    checkTest("Exactly 2 seconds TTC", 250, 2, true,
              safe, RiskLevel::WARNING);

    // 7. HYSTERESIS RELEASE TESTS

    checkTest("Critical released at 70 cm", 70, 5, true,
              RiskLevel::CRITICAL, RiskLevel::DANGER);

    checkTest("Danger released at 120 cm", 120, 5, true,
              RiskLevel::DANGER, RiskLevel::WARNING);

    checkTest("Warning released at 170 cm", 170, 5, true,
              RiskLevel::WARNING, RiskLevel::WARNING);

    // 8. ADDITIONAL INVALID DATA TESTS

    checkTest("Sensor reports invalid", 150, 5, false,
              safe, RiskLevel::UNRELIABLE);

    checkTest("Negative distance", -10, 5, true,
              safe, RiskLevel::UNRELIABLE);

    checkTest("NaN distance", nanValue, 5, true,
              safe, RiskLevel::UNRELIABLE);

    checkTest("Infinite distance", infinity, 5, true,
              safe, RiskLevel::UNRELIABLE);

    checkTest("NaN TTC fallback", 140, nanValue, true,
              safe, RiskLevel::WARNING);

    checkTest("Infinite TTC fallback", 250, infinity, true,
              safe, RiskLevel::WARNING);

    // 9. SEQUENTIAL DISTANCE TESTS

    RiskLevel previous = RiskLevel::SAFE;

    // Start at a safe distance
    previous = detectObstacle(250, 5, true, previous);
    checkTest("Sequence 1 - Warning", 250, 5, true,
              RiskLevel::WARNING, previous);

    // Obstacle approaches
    checkTest("Sequence 2 - Warning", 140, 5, true,
              previous, RiskLevel::WARNING);
    previous = detectObstacle(140, 5, true, previous);

    previous = detectObstacle(80, 5, true, previous);
    checkTest("Sequence 3 - Danger", 80, 5, true,
              RiskLevel::WARNING, previous);

    previous = detectObstacle(30, 5, true, previous);
    checkTest("Sequence 4 - Critical", 30, 5, true,
              RiskLevel::DANGER, previous);

    // Obstacle moves away
    previous = detectObstacle(60, 5, true, previous);
    checkTest("Sequence 5 - Critical hold", 60, 5, true,
              RiskLevel::CRITICAL, previous);

    previous = detectObstacle(75, 5, true, previous);
    checkTest("Sequence 6 - Danger", 75, 5, true,
              RiskLevel::CRITICAL, previous);

    previous = detectObstacle(125, 5, true, previous);
    checkTest("Sequence 7 - Warning", 125, 5, true,
              RiskLevel::DANGER, previous);

    checkTest("Sequence 8 - Warning", 170, 5, true,
              previous, RiskLevel::WARNING);

    // FINAL TEST SUMMARY

    std::cout << "\n------------------------" << std::endl;
    std::cout << "Passed: " << passedTests << std::endl;
    std::cout << "Failed: " << failedTests << std::endl;
    std::cout << "------------------------" << std::endl;

    if (failedTests == 0) {
        std::cout << "All tests passed!" << std::endl;
        return 0;
    }

    std::cout << "Some tests failed!" << std::endl;
    return 1;
#endif
}
