#include "imu.h"
#include <cassert>
#include <cmath>

int main() {
    using namespace Imu;
    assert(identify(0x68) == Model::Mpu6050);
    assert(identify(0x70) == Model::Mpu6500);
    for (int id = 0; id < 256; ++id) {
        int regs[256];
        for (auto& r : regs) r = -1;
        bool ok = configure(identify(id), [&](uint8_t r, uint8_t v) {
            regs[r] = v;
            return true;
        });
        if (id != 0x68 && id != 0x70) {
            assert(!ok);
            for (auto r : regs) assert(r == -1);
            continue;
        }
        assert(ok && regs[0x6b] == 1 && regs[0x6c] == 0);
        assert(regs[0x1b] == 0 && regs[0x1c] == 0 && regs[0x1a] == 5);
        assert(regs[0x1d] == (id == 0x70 ? 5 : -1));
        assert(!configure(identify(id), [](uint8_t r, uint8_t) { return r != 0x1b; }));
    }
    uint8_t b[14] = {0x40,0, 0xc0,0, 0,0, 0xaa,0xbb, 0,131, 0xff,0x7d, 0,0};
    SensorData d{};
    decode(b, d);
    assert(d.accel_x == 9.80665f && d.accel_y == -9.80665f && d.accel_z == 0);
    assert(std::fabs(d.gyro_x - 0.017453293f) < 1e-7f);
    assert(d.gyro_y == -d.gyro_x && d.gyro_z == 0);
}
