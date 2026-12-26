// Build with src/obstacle_detection.cpp, once normally and once with -DP05_BENCH=1.
#include "obstacle_detection.h"
#include <cassert>
#include <iostream>

using R = RiskLevel;

void checkBand(R lower, R higher, float entry, float release) {
    assert(detectObstacle(entry, 5, true, lower) == lower);
    assert(detectObstacle(entry - 0.1f, 5, true, lower) == higher);
    assert(detectObstacle(entry, 5, true, higher) == higher);
    assert(detectObstacle(release - 0.1f, 5, true, higher) == higher);
    assert(detectObstacle(release, 5, true, higher) == lower);
}

int main() {
#if defined(P05_BENCH) && P05_BENCH
    checkBand(R::SAFE, R::WARNING, 80, 90);
    checkBand(R::WARNING, R::DANGER, 50, 60);
    checkBand(R::DANGER, R::CRITICAL, 25, 35);
#else
    checkBand(R::SAFE, R::WARNING, 150, 170);
    checkBand(R::WARNING, R::DANGER, 100, 120);
    checkBand(R::DANGER, R::CRITICAL, 50, 70);
#endif
    assert(detectObstacle(250, 2, true, R::SAFE) == R::SAFE);
    assert(detectObstacle(250, 1.99f, true, R::SAFE) == R::DANGER);
    assert(detectObstacle(250, 1, true, R::SAFE) == R::DANGER);
    assert(detectObstacle(250, 0.99f, true, R::SAFE) == R::CRITICAL);
    assert(detectObstacle(10, 0.5f, false, R::CRITICAL) == R::UNRELIABLE);
    assert(detectObstacle(2, 5, true, R::SAFE) == R::CRITICAL);
    assert(detectObstacle(19.9f, 5, true, R::CRITICAL) == R::CRITICAL);
    assert(detectObstacle(20, 5, true, R::SAFE) == R::CRITICAL);
    assert(detectObstacle(400, 5, true, R::SAFE) == R::SAFE);
    std::cout << "24 distance, hysteresis, TTC and validity checks passed\n";
}
