// Builds stb_image for PNG only, decoding from memory; cubeui reads the files itself.
#define STB_IMAGE_IMPLEMENTATION
#define STBI_ONLY_PNG
#define STBI_NO_STDIO
#include "stb_image.h"
