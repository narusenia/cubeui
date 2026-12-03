-- SDL3 as a static library, video and events only; the C3 declarations live in backend/sdl3/src
local src, out = c3ro.source_dir, c3ro.out_dir
c3ro.run("cmake", { "-S", src, "-B", out .. "/b", "-DCMAKE_BUILD_TYPE=Release",
  "-DSDL_SHARED=OFF", "-DSDL_STATIC=ON", "-DSDL_TEST_LIBRARY=OFF", "-DSDL_EXAMPLES=OFF",
  "-DSDL_AUDIO=OFF", "-DSDL_JOYSTICK=OFF", "-DSDL_HAPTIC=OFF", "-DSDL_CAMERA=OFF", "-DSDL_SENSOR=OFF",
  "-DSDL_HIDAPI=OFF", "-DSDL_POWER=OFF", "-DSDL_DIALOG=OFF", "-DSDL_TRAY=OFF",
  "-DCMAKE_OSX_DEPLOYMENT_TARGET=12.0" })
c3ro.run("cmake", { "--build", out .. "/b", "--parallel", "--config", "Release" })

local link = { "SDL3" }
local lib = out .. "/b/libSDL3.a"
if c3ro.target.os == "macos" then
  for _, f in ipairs({ "Cocoa", "IOKit", "CoreVideo", "CoreFoundation", "Carbon", "Metal", "QuartzCore",
      "UniformTypeIdentifiers", "GameController", "CoreHaptics", "AVFoundation", "CoreMedia", "AudioToolbox", "CoreAudio", "ForceFeedback" }) do
    link[#link + 1] = f .. ".framework"
  end
end
return {
  provides = "sdl3",
  version = "3.4.22",
  sources = {},
  linked_libs = { lib },
  link = link,
}
