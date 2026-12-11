#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>

// Whether dynarmic can get the executable memory it needs. Without it,
// starting a game kills the app.
bool touchhle_ios_jit_available(void);

// Whether that came from an attached debugger rather than from the
// `dynamic-codesigning` entitlement. A debugger has to be re-attached every
// time the app starts as a new process; the entitlement does not.
bool touchhle_ios_jit_is_from_debugger(void);

// Whether executable memory can actually be produced. A debugger can be
// attached (so touchhle_ios_jit_available() is true) without its JIT being
// enabled for this process, and starting a game in that state kills the app.
bool touchhle_ios_jit_usable(void);

// The emulator core lives in a dylib that the app loads at runtime (see
// EmulatorCore.swift), so its entry points are found with dlsym rather than
// declared here. Only the SDL shim below is part of the app binary.

typedef int32_t (*TouchHLEIOSRunGameFn)(
    const char *path,
    int32_t scale_hack,
    int32_t orientation,
    int32_t network_access,
    int32_t analog_stick_tilt_controls
);

int32_t touchhle_ios_launch_game(
    TouchHLEIOSRunGameFn run_game,
    const char *path,
    int32_t scale_hack,
    int32_t orientation,
    int32_t network_access,
    int32_t analog_stick_tilt_controls
);
