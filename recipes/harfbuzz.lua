-- HarfBuzz as a static library without FreeType, GLib, ICU or CoreText; the C3 declarations live in text/src
local src, out = c3ro.source_dir, c3ro.out_dir
local configure = { "-S", src, "-B", out .. "/b", "-DCMAKE_BUILD_TYPE=Release", "-DBUILD_SHARED_LIBS=OFF",
  "-DHB_HAVE_FREETYPE=OFF", "-DHB_HAVE_GLIB=OFF", "-DHB_HAVE_ICU=OFF", "-DHB_HAVE_CORETEXT=OFF",
  "-DHB_HAVE_GOBJECT=OFF", "-DHB_BUILD_SUBSET=OFF", "-DHB_BUILD_UTILS=OFF", "-DHB_BUILD_TESTS=OFF",
  "-DCMAKE_OSX_DEPLOYMENT_TARGET=12.0" }
-- without stack cookies: their handler comes from msvcrt.lib and clashes with the vcruntime.lib c3c links
if c3ro.target.os == "windows" then configure[#configure + 1] = "-DCMAKE_CXX_FLAGS_INIT=/GS-" end
c3ro.run("cmake", configure)
c3ro.run("cmake", { "--build", out .. "/b", "--parallel", "--config", "Release", "--target", "harfbuzz" })

-- Visual Studio generators build per configuration, into Release/ with MSVC's library name
local lib = c3ro.target.os == "windows" and out .. "/b/Release/harfbuzz.lib" or out .. "/b/libharfbuzz.a"
local link = { "harfbuzz" }
if c3ro.target.os == "macos" then link[#link + 1] = "c++" elseif c3ro.target.os ~= "windows" then link[#link + 1] = "stdc++" end
return {
  provides = "harfbuzz",
  version = "15.2.0",
  sources = {},
  linked_libs = { lib },
  link = link,
}
