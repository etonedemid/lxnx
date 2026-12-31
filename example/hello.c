// An ordinary Linux program, built against musl, that knows nothing about the Switch. It tries a little of everything the
// layer offers and prints one line per check. The output ends up in lx.log in the root folder on the SD card.
#include <dirent.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/epoll.h>
#include <sys/eventfd.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/utsname.h>
#include <time.h>
#include <unistd.h>

static int failed;
static void check(const char *what, int ok) {
    printf("%-34s %s\n", what, ok ? "ok" : "FAILED");
    failed += !ok;
}

static int constructed;
__attribute__((constructor)) static void construct(void) { constructed = 1; }

static __thread int tls_value = 7;   // initialised, so it has to come out of the TLS image
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static long counter;
static void *add(void *arg) {
    int fresh = tls_value == 7;
    tls_value = (int)(intptr_t)arg;
    for (int i = 0; i < 100000; i++) { pthread_mutex_lock(&lock); counter++; pthread_mutex_unlock(&lock); }
    return (void *)(intptr_t)(fresh && tls_value == (int)(intptr_t)arg);
}

static void *wake(void *arg) {
    usleep(50000);
    uint64_t one = 1;
    return (void *)(intptr_t)(write(*(int *)arg, &one, 8) == 8);
}

static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }

int main(int argc, char **argv) {
    struct utsname u;
    uname(&u);
    printf("hello from %s %s (%s), %d argument(s), %s\n", u.sysname, u.release, u.machine, argc, argv[0]);
    check("constructor ran", constructed);
    check("environment", getenv("HOME") && !strcmp(getenv("HOME"), "/home"));

    // files
    mkdir("/tmp/dir", 0777);
    int fd = open("/tmp/dir/a.txt", O_RDWR | O_CREAT | O_TRUNC, 0666);
    char buf[32] = "";
    check("write, seek, read", write(fd, "hello, file", 11) == 11 && lseek(fd, 7, SEEK_SET) == 7 && read(fd, buf, 31) == 4 && !strcmp(buf, "file"));
    close(fd);
    struct stat st;
    check("rename, stat", !rename("/tmp/dir/a.txt", "/tmp/dir/b.txt") && !stat("/tmp/dir/b.txt", &st) && st.st_size == 11 && stat("/tmp/dir/a.txt", &st));
    int seen = 0;
    DIR *d = opendir("/tmp/dir");
    for (struct dirent *e; d && (e = readdir(d));) seen += !strcmp(e->d_name, "b.txt");
    if (d) closedir(d);
    check("list a folder", seen == 1);
    check("remove", !unlink("/tmp/dir/b.txt") && !rmdir("/tmp/dir"));

    // memory
    size_t big = 32 << 20;
    char *m = mmap(NULL, big, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    int ok = m != MAP_FAILED && !mprotect(m + (1 << 20), 1 << 20, PROT_READ | PROT_WRITE) && !m[1 << 20];
    if (ok) { memset(m + (1 << 20), 0x55, 1 << 20); ok = m[(2 << 20) - 1] == 0x55 && !munmap(m, big); }
    check("reserve, commit, release memory", ok);
    char *z = mmap(NULL, 4096, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    fd = open("/tmp/map.bin", O_RDWR | O_CREAT | O_TRUNC, 0666);
    ok = write(fd, "mapped", 7) == 7 && (m = mmap(NULL, 4096, PROT_READ, MAP_PRIVATE, fd, 0)) != MAP_FAILED;
    close(fd);
    z[0] = 1;
    ok = ok && !madvise(z, 4096, MADV_DONTNEED) && !madvise(m, 4096, MADV_DONTNEED);
    check("drop memory: a file comes back", ok && !z[0] && !strcmp(m, "mapped"));
    unlink("/tmp/map.bin");

    // threads
    pthread_t t[4];
    int tls = 1;
    for (int i = 0; i < 4; i++) pthread_create(&t[i], NULL, add, (void *)(intptr_t)(i + 100));
    for (int i = 0; i < 4; i++) { void *r; pthread_join(t[i], &r); tls &= (int)(intptr_t)r; }
    check("4 threads and a mutex", counter == 400000);
    check("thread-local storage", tls && tls_value == 7);

    // waiting on something another thread does
    int ev = eventfd(0, 0), ep = epoll_create1(0);
    struct epoll_event e = { .events = EPOLLIN, .data.u64 = 42 }, got = { 0 };
    epoll_ctl(ep, EPOLL_CTL_ADD, ev, &e);
    double t0 = now();
    check("epoll times out", epoll_wait(ep, &got, 1, 20) == 0 && now() - t0 >= 0.019);
    pthread_create(&t[0], NULL, wake, &ev);
    check("epoll wakes up", epoll_wait(ep, &got, 1, 5000) == 1 && got.data.u64 == 42);
    pthread_join(t[0], NULL);
    close(ep); close(ev);

    printf(failed ? "%d checks FAILED\n" : "all checks passed\n", failed);
    return failed;
}
