/* Verify the target data model and 64-bit arithmetic in the guest. */
#include <stdint.h>
#include <stdio.h>

int
main(void)
{
	uint64_t v = UINT64_C(0x123456789abcdef0);

	if ((uint32_t)(v >> 32) != UINT32_C(0x12345678) ||
	    (uint32_t)v != UINT32_C(0x9abcdef0))
		return 1;
#if defined(__x86_64__)
	if (sizeof(void *) != 8 || sizeof(long) != 8 || sizeof(int) != 4)
		return 2;
	printf("TC-LP64-OK %zu %zu %zu\n", sizeof(void *), sizeof(long),
	    sizeof(int));
#else
	if (sizeof(void *) != 4 || sizeof(long) != 4 || sizeof(int) != 4)
		return 2;
	printf("TC-ILP32-OK %zu %zu %zu\n", sizeof(void *), sizeof(long),
	    sizeof(int));
#endif
	return 0;
}
