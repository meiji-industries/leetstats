#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <sys/ioctl.h>
#include <unistd.h>
#ifdef __APPLE__
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <sys/attr.h>
#include <sys/mount.h>
#include <sys/sysctl.h>
#else
#include <sys/statfs.h>
#endif
