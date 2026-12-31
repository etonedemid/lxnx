/* Guest-side (musl) entry. The Horizon side calls lx_guest_entry() on the thread that should become the guest's main
 * thread; we start musl the way a Linux kernel would, with argv/envp/auxv on a block it gives us. */
int __libc_start_main(int (*)(int, char **, char **), int, char **);
int lx_guest_main(int, char **, char **); /* the program's main(), renamed by prelink.sh */

/* argv block layout: argc args, NULL, envs, NULL, aux pairs, AT_NULL */
int lx_guest_entry(long *block)
{
	return __libc_start_main(lx_guest_main, (int)block[0], (char **)(block + 1));
}
