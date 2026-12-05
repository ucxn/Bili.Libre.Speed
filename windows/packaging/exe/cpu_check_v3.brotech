#include <intrin.h>

/*
 * 32-bit zero-CRT helper DLL embedded into the Windows x64 Inno Setup installer.
 * Loaded on demand (delayload) only when the OS fast-path check does not confirm AVX2.
 * Mirrors windows/runner/pc_check.cpp: verifies full x86-64-v3 (AVX2, BMI1/2, FMA,
 * F16C, MOVBE, LZCNT) and OS YMM register state saving (OSXSAVE + XGETBV).
 */
__declspec(dllexport) int __cdecl PcCheckV3(void) {
  int r[4];
  __cpuid(r, 0);
  if (r[0] < 7) return 0;

  __cpuid(r, 1);
  /* FMA(12), MOVBE(22), OSXSAVE(27), AVX(28), F16C(29) */
  if ((r[2] & 0x38401000) != 0x38401000) return 0;
  if ((_xgetbv(0) & 6) != 6) return 0;

  __cpuidex(r, 7, 0);
  /* BMI1(3), AVX2(5), BMI2(8) */
  if ((r[1] & 0x128) != 0x128) return 0;

  __cpuid(r, (int)0x80000000);
  if ((unsigned int)r[0] < 0x80000001U) return 0;
  __cpuid(r, (int)0x80000001);
  /* LZCNT(5) */
  return (r[2] >> 5) & 1;
}