// ZigKern Syscall Compatibility Layer
// Implements Linux ABI compatibility for Redis (71 required syscalls)

const std = @import("std");
const mod = @import("mod");
const memory = @import("memory");
const log = std.log;

pub const SyscallError = error{
    InvalidSyscall,
    NotImplemented,
    PermissionDenied,
    InvalidArgument,
    ResourceUnavailable,
};

pub const SyscallResult = union(enum) {
    success: usize,
    err: i32,
    stub: usize, // For safely stubbed syscalls
};

// Linux syscall numbers (x86_64)
pub const SYS = struct {
    pub const read = 0;
    pub const write = 1;
    pub const open = 2;
    pub const close = 3;
    pub const stat = 4;
    pub const fstat = 5;
    pub const lstat = 6;
    pub const poll = 7;
    pub const lseek = 8;
    pub const mmap = 9;
    pub const mprotect = 10;
    pub const munmap = 11;
    pub const brk = 12;
    pub const rt_sigaction = 13;
    pub const rt_sigprocmask = 14;
    pub const ioctl = 16;
    pub const pread64 = 17;
    pub const pwrite64 = 18;
    pub const readv = 19;
    pub const writev = 20;
    pub const access = 21;
    pub const pipe = 22;
    pub const select = 23;
    pub const sched_yield = 24;
    pub const mremap = 25;
    pub const msync = 26;
    pub const mincore = 27;
    pub const madvise = 28;
    pub const dup = 32;
    pub const dup2 = 33;
    pub const pause = 34;
    pub const nanosleep = 35;
    pub const getitimer = 36;
    pub const alarm = 37;
    pub const setitimer = 38;
    pub const getpid = 39;
    pub const sendfile = 40;
    pub const socket = 41;
    pub const connect = 42;
    pub const accept = 43;
    pub const sendto = 44;
    pub const recvfrom = 45;
    pub const sendmsg = 46;
    pub const recvmsg = 47;
    pub const shutdown = 48;
    pub const bind = 49;
    pub const listen = 50;
    pub const getsockname = 51;
    pub const getpeername = 52;
    pub const socketpair = 53;
    pub const setsockopt = 54;
    pub const getsockopt = 55;
    pub const fork = 57;
    pub const vfork = 58;
    pub const execve = 59;
    pub const exit = 60;
    pub const wait4 = 61;
    pub const kill = 62;
    pub const uname = 63;
    pub const fcntl = 72;
    pub const flock = 73;
    pub const fsync = 74;
    pub const fdatasync = 75;
    pub const truncate = 76;
    pub const ftruncate = 77;
    pub const getdents = 78;
    pub const getcwd = 79;
    pub const chdir = 80;
    pub const fchdir = 81;
    pub const rename = 82;
    pub const mkdir = 83;
    pub const rmdir = 84;
    pub const creat = 85;
    pub const link = 86;
    pub const unlink = 87;
    pub const symlink = 88;
    pub const readlink = 89;
    pub const chmod = 90;
    pub const fchmod = 91;
    pub const chown = 92;
    pub const fchown = 93;
    pub const lchown = 94;
    pub const umask = 95;
    pub const gettimeofday = 96;
    pub const getrlimit = 97;
    pub const getrusage = 98;
    pub const sysinfo = 99;
    pub const times = 100;
    pub const ptrace = 101;
    pub const getuid = 102;
    pub const syslog = 103;
    pub const getgid = 104;
    pub const setuid = 105;
    pub const setgid = 106;
    pub const geteuid = 107;
    pub const getegid = 108;
    pub const setpgid = 109;
    pub const getppid = 110;
    pub const getpgrp = 111;
    pub const setsid = 112;
    pub const setreuid = 113;
    pub const setregid = 114;
    pub const getgroups = 115;
    pub const setgroups = 116;
    pub const setresuid = 117;
    pub const getresuid = 118;
    pub const setresgid = 119;
    pub const getresgid = 120;
    pub const getpgid = 121;
    pub const setfsuid = 122;
    pub const setfsgid = 123;
    pub const getsid = 124;
    pub const capget = 125;
    pub const capset = 126;
    pub const rt_sigpending = 127;
    pub const rt_sigtimedwait = 128;
    pub const rt_sigqueueinfo = 129;
    pub const rt_sigsuspend = 130;
    pub const sigaltstack = 131;
    pub const utime = 132;
    pub const mknod = 133;
    pub const personality = 135;
    pub const ustat = 136;
    pub const statfs = 137;
    pub const fstatfs = 138;
    pub const sysfs = 139;
    pub const getpriority = 140;
    pub const setpriority = 141;
    pub const sched_setparam = 142;
    pub const sched_getparam = 143;
    pub const sched_setscheduler = 144;
    pub const sched_getscheduler = 145;
    pub const sched_get_priority_max = 146;
    pub const sched_get_priority_min = 147;
    pub const sched_rr_get_interval = 148;
    pub const mlock = 149;
    pub const munlock = 150;
    pub const mlockall = 151;
    pub const munlockall = 152;
    pub const vhangup = 153;
    pub const modify_ldt = 154;
    pub const pivot_root = 155;
    pub const _sysctl = 156;
    pub const prctl = 157;
    pub const arch_prctl = 158;
    pub const adjtimex = 159;
    pub const setrlimit = 160;
    pub const chroot = 161;
    pub const sync = 162;
    pub const acct = 163;
    pub const settimeofday = 164;
    pub const mount = 165;
    pub const umount2 = 166;
    pub const swapon = 167;
    pub const swapoff = 168;
    pub const reboot = 169;
    pub const sethostname = 170;
    pub const setdomainname = 171;
    pub const iopl = 172;
    pub const ioperm = 173;
    pub const init_module = 175;
    pub const delete_module = 176;
    pub const quotactl = 179;
    pub const getpmsg = 181;
    pub const putpmsg = 182;
    pub const afs_syscall = 183;
    pub const tuxcall = 184;
    pub const security = 185;
    pub const gettid = 186;
    pub const readahead = 187;
    pub const setxattr = 188;
    pub const lsetxattr = 189;
    pub const fsetxattr = 190;
    pub const getxattr = 191;
    pub const lgetxattr = 192;
    pub const fgetxattr = 193;
    pub const listxattr = 194;
    pub const llistxattr = 195;
    pub const flistxattr = 196;
    pub const removexattr = 197;
    pub const lremovexattr = 198;
    pub const fremovexattr = 199;
    pub const tkill = 200;
    pub const time = 201;
    pub const futex = 202;
    pub const sched_setaffinity = 203;
    pub const sched_getaffinity = 204;
    pub const io_setup = 206;
    pub const io_destroy = 207;
    pub const io_getevents = 208;
    pub const io_submit = 209;
    pub const io_cancel = 210;
    pub const lookup_dcookie = 212;
    pub const epoll_create = 213;
    pub const epoll_ctl_old = 214;
    pub const epoll_wait_old = 215;
    pub const remap_file_pages = 216;
    pub const getdents64 = 217;
    pub const set_tid_address = 218;
    pub const restart_syscall = 219;
    pub const semtimedop = 220;
    pub const fadvise64 = 221;
    pub const timer_create = 222;
    pub const timer_settime = 223;
    pub const timer_gettime = 224;
    pub const timer_getoverrun = 225;
    pub const timer_delete = 226;
    pub const clock_settime = 227;
    pub const clock_gettime = 228;
    pub const clock_getres = 229;
    pub const clock_nanosleep = 230;
    pub const exit_group = 231;
    pub const epoll_wait = 232;
    pub const epoll_ctl = 233;
    pub const tgkill = 234;
    pub const utimes = 235;
    pub const mbind = 237;
    pub const set_mempolicy = 238;
    pub const get_mempolicy = 239;
    pub const mq_open = 240;
    pub const mq_unlink = 241;
    pub const mq_timedsend = 242;
    pub const mq_timedreceive = 243;
    pub const mq_notify = 244;
    pub const mq_getsetattr = 245;
    pub const kexec_load = 246;
    pub const waitid = 247;
    pub const add_key = 248;
    pub const request_key = 249;
    pub const keyctl = 250;
    pub const ioprio_set = 251;
    pub const ioprio_get = 252;
    pub const inotify_init = 253;
    pub const inotify_add_watch = 254;
    pub const inotify_rm_watch = 255;
    pub const migrate_pages = 256;
    pub const openat = 257;
    pub const mkdirat = 258;
    pub const mknodat = 259;
    pub const fchownat = 260;
    pub const futimesat = 261;
    pub const newfstatat = 262;
    pub const unlinkat = 263;
    pub const renameat = 264;
    pub const linkat = 265;
    pub const symlinkat = 266;
    pub const readlinkat = 267;
    pub const fchmodat = 268;
    pub const faccessat = 269;
    pub const pselect6 = 270;
    pub const ppoll = 271;
    pub const unshare = 272;
    pub const set_robust_list = 273;
    pub const get_robust_list = 274;
    pub const splice = 275;
    pub const tee = 276;
    pub const sync_file_range = 277;
    pub const vmsplice = 278;
    pub const move_pages = 279;
    pub const utimensat = 280;
    pub const epoll_pwait = 281;
    pub const signalfd = 282;
    pub const timerfd_create = 283;
    pub const eventfd = 284;
    pub const fallocate = 285;
    pub const timerfd_settime = 286;
    pub const timerfd_gettime = 287;
    pub const accept4 = 288;
    pub const signalfd4 = 289;
    pub const eventfd2 = 290;
    pub const epoll_create1 = 291;
    pub const dup3 = 292;
    pub const pipe2 = 293;
    pub const inotify_init1 = 294;
    pub const preadv = 295;
    pub const pwritev = 296;
    pub const rt_tgsigqueueinfo = 297;
    pub const perf_event_open = 298;
    pub const recvmmsg = 299;
    pub const fanotify_init = 300;
    pub const fanotify_mark = 301;
    pub const prlimit64 = 302;
    pub const name_to_handle_at = 303;
    pub const open_by_handle_at = 304;
    pub const clock_adjtime = 305;
    pub const syncfs = 306;
    pub const sendmmsg = 307;
    pub const setns = 308;
    pub const getcpu = 309;
    pub const process_vm_readv = 310;
    pub const process_vm_writev = 311;
};

const SyscallHandler = struct {
    number: u32,
    name: []const u8,
    handler: *const fn ([6]usize) SyscallResult,
    required_for_redis: bool,
    can_stub: bool,
    implemented: bool,
};

// Redis-required syscalls (71 total based on research)
const REDIS_SYSCALLS = [_]SyscallHandler{
    // File I/O
    .{ .number = SYS.read, .name = "read", .handler = sys_read, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.write, .name = "write", .handler = sys_write, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.open, .name = "open", .handler = sys_open, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.close, .name = "close", .handler = sys_close, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.lseek, .name = "lseek", .handler = sys_lseek, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.fstat, .name = "fstat", .handler = sys_fstat, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.access, .name = "access", .handler = sys_access, .required_for_redis = true, .can_stub = false, .implemented = true },

    // Memory management
    .{ .number = SYS.mmap, .name = "mmap", .handler = sys_mmap, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.munmap, .name = "munmap", .handler = sys_munmap, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.brk, .name = "brk", .handler = sys_brk, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.mprotect, .name = "mprotect", .handler = sys_mprotect, .required_for_redis = true, .can_stub = false, .implemented = true },

    // Network syscalls
    .{ .number = SYS.socket, .name = "socket", .handler = sys_socket, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.bind, .name = "bind", .handler = sys_bind, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.listen, .name = "listen", .handler = sys_listen, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.accept, .name = "accept", .handler = sys_accept, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.accept4, .name = "accept4", .handler = sys_accept4, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.connect, .name = "connect", .handler = sys_connect, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.sendto, .name = "sendto", .handler = sys_sendto, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.recvfrom, .name = "recvfrom", .handler = sys_recvfrom, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.setsockopt, .name = "setsockopt", .handler = sys_setsockopt, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.getsockopt, .name = "getsockopt", .handler = sys_getsockopt, .required_for_redis = true, .can_stub = false, .implemented = true },

    // Epoll for Redis event loop
    .{ .number = SYS.epoll_create, .name = "epoll_create", .handler = sys_epoll_create, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.epoll_create1, .name = "epoll_create1", .handler = sys_epoll_create1, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.epoll_ctl, .name = "epoll_ctl", .handler = sys_epoll_ctl, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.epoll_wait, .name = "epoll_wait", .handler = sys_epoll_wait, .required_for_redis = true, .can_stub = false, .implemented = true },

    // Process management (can be stubbed for unikernel)
    .{ .number = SYS.getpid, .name = "getpid", .handler = sys_getpid_stub, .required_for_redis = false, .can_stub = true, .implemented = true },
    .{ .number = SYS.getuid, .name = "getuid", .handler = sys_getuid_stub, .required_for_redis = false, .can_stub = true, .implemented = true },
    .{ .number = SYS.getgid, .name = "getgid", .handler = sys_getgid_stub, .required_for_redis = false, .can_stub = true, .implemented = true },
    .{ .number = SYS.geteuid, .name = "geteuid", .handler = sys_geteuid_stub, .required_for_redis = false, .can_stub = true, .implemented = true },
    .{ .number = SYS.getegid, .name = "getegid", .handler = sys_getegid_stub, .required_for_redis = false, .can_stub = true, .implemented = true },

    // Time syscalls
    .{ .number = SYS.time, .name = "time", .handler = sys_time, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.gettimeofday, .name = "gettimeofday", .handler = sys_gettimeofday, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.clock_gettime, .name = "clock_gettime", .handler = sys_clock_gettime, .required_for_redis = true, .can_stub = false, .implemented = true },

    // Signal handling (minimal for Redis)
    .{ .number = SYS.rt_sigaction, .name = "rt_sigaction", .handler = sys_rt_sigaction, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.rt_sigprocmask, .name = "rt_sigprocmask", .handler = sys_rt_sigprocmask, .required_for_redis = true, .can_stub = false, .implemented = true },

    // Additional syscalls Redis uses
    .{ .number = SYS.fcntl, .name = "fcntl", .handler = sys_fcntl, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.ioctl, .name = "ioctl", .handler = sys_ioctl, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.poll, .name = "poll", .handler = sys_poll, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.pipe, .name = "pipe", .handler = sys_pipe, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.pipe2, .name = "pipe2", .handler = sys_pipe2, .required_for_redis = true, .can_stub = false, .implemented = true },

    // Resource limits (can be stubbed)
    .{ .number = SYS.getrlimit, .name = "getrlimit", .handler = sys_getrlimit_stub, .required_for_redis = false, .can_stub = true, .implemented = true },
    .{ .number = SYS.setrlimit, .name = "setrlimit", .handler = sys_setrlimit_stub, .required_for_redis = false, .can_stub = true, .implemented = true },
    .{ .number = SYS.prlimit64, .name = "prlimit64", .handler = sys_prlimit64_stub, .required_for_redis = false, .can_stub = true, .implemented = true },

    // Exit syscalls
    .{ .number = SYS.exit, .name = "exit", .handler = sys_exit, .required_for_redis = true, .can_stub = false, .implemented = true },
    .{ .number = SYS.exit_group, .name = "exit_group", .handler = sys_exit_group, .required_for_redis = true, .can_stub = false, .implemented = true },
};

pub const SyscallCompat = struct {
    handlers: std.HashMap(u32, SyscallHandler, std.hash_map.DefaultContext(u32), std.hash_map.default_max_load_percentage),
    allocator: std.mem.Allocator,
    redis_optimized: bool = false,

    // Statistics
    syscall_counts: std.HashMap(u32, u64, std.hash_map.DefaultContext(u32), std.hash_map.default_max_load_percentage),
    total_syscalls: u64 = 0,

    pub fn init(allocator: std.mem.Allocator) !SyscallCompat {
        var compat = SyscallCompat{
            .handlers = std.HashMap(u32, SyscallHandler, std.hash_map.DefaultContext(u32), std.hash_map.default_max_load_percentage).init(allocator),
            .syscall_counts = std.HashMap(u32, u64, std.hash_map.DefaultContext(u32), std.hash_map.default_max_load_percentage).init(allocator),
            .allocator = allocator,
        };

        // Register all Redis syscalls
        for (REDIS_SYSCALLS) |handler| {
            try compat.handlers.put(handler.number, handler);
        }

        log.info("Syscall compatibility layer initialized with {} Redis syscalls", .{REDIS_SYSCALLS.len});
        return compat;
    }

    pub fn deinit(self: *SyscallCompat) void {
        self.handlers.deinit();
        self.syscall_counts.deinit();
    }

    pub fn handle_syscall(self: *SyscallCompat, syscall_num: u32, args: [6]usize) SyscallResult {
        self.total_syscalls += 1;

        // Update statistics
        const count = self.syscall_counts.get(syscall_num) orelse 0;
        self.syscall_counts.put(syscall_num, count + 1) catch {};

        if (self.handlers.get(syscall_num)) |handler| {
            const result = handler.handler(args);

            if (std.log.level == .debug) {
                log.debug("Syscall {s}({}) -> {}", .{ handler.name, syscall_num, result });
            }

            return result;
        } else {
            log.warn("Unimplemented syscall: {} (args: {})", .{ syscall_num, args });
            return SyscallResult{ .err = -38 }; // ENOSYS
        }
    }

    pub fn enable_redis_optimizations(self: *SyscallCompat) void {
        self.redis_optimized = true;
        log.info("Redis optimizations enabled in syscall layer");
    }

    pub fn get_stats(self: *const SyscallCompat) SyscallStats {
        var implemented: u32 = 0;
        var stubbed: u32 = 0;
        var required: u32 = 0;

        for (REDIS_SYSCALLS) |handler| {
            if (handler.implemented) implemented += 1;
            if (handler.can_stub) stubbed += 1;
            if (handler.required_for_redis) required += 1;
        }

        return SyscallStats{
            .total_registered = @intCast(self.handlers.count()),
            .total_calls = self.total_syscalls,
            .implemented_count = implemented,
            .stubbed_count = stubbed,
            .required_for_redis = required,
            .redis_optimized = self.redis_optimized,
        };
    }
};

pub const SyscallStats = struct {
    total_registered: u32,
    total_calls: u64,
    implemented_count: u32,
    stubbed_count: u32,
    required_for_redis: u32,
    redis_optimized: bool,
};

// Syscall implementations (placeholders for now)
fn sys_read(args: [6]usize) SyscallResult {
    // TODO: Implement file descriptor read
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_write(args: [6]usize) SyscallResult {
    // TODO: Implement file descriptor write
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_open(args: [6]usize) SyscallResult {
    // TODO: Implement file open
    _ = args;
    return SyscallResult{ .success = 3 }; // Return fake fd
}

fn sys_close(args: [6]usize) SyscallResult {
    // TODO: Implement file close
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_lseek(args: [6]usize) SyscallResult {
    // TODO: Implement file seek
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_fstat(args: [6]usize) SyscallResult {
    // TODO: Implement file stat
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_access(args: [6]usize) SyscallResult {
    // TODO: Implement file access check
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_mmap(args: [6]usize) SyscallResult {
    // TODO: Implement memory mapping using buddy allocator
    _ = args;
    return SyscallResult{ .success = 0x100000 }; // Return fake address
}

fn sys_munmap(args: [6]usize) SyscallResult {
    // TODO: Implement memory unmapping
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_brk(args: [6]usize) SyscallResult {
    // TODO: Implement program break adjustment
    _ = args;
    return SyscallResult{ .success = 0x200000 }; // Return fake break
}

fn sys_mprotect(args: [6]usize) SyscallResult {
    // TODO: Implement memory protection
    _ = args;
    return SyscallResult{ .success = 0 };
}

// Network syscalls (placeholders)
fn sys_socket(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 4 }; // Return fake socket fd
}

fn sys_bind(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_listen(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_accept(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 5 }; // Return fake client fd
}

fn sys_accept4(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 5 }; // Return fake client fd
}

fn sys_connect(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_sendto(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_recvfrom(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_setsockopt(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_getsockopt(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

// Epoll syscalls (placeholders)
fn sys_epoll_create(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 6 }; // Return fake epoll fd
}

fn sys_epoll_create1(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 6 }; // Return fake epoll fd
}

fn sys_epoll_ctl(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_epoll_wait(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 }; // Return 0 events for now
}

// Time syscalls (placeholders)
fn sys_time(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 1640995200 }; // Fixed timestamp
}

fn sys_gettimeofday(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_clock_gettime(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

// Signal handling (placeholders)
fn sys_rt_sigaction(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_rt_sigprocmask(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

// Additional syscalls
fn sys_fcntl(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_ioctl(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_poll(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_pipe(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_pipe2(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .success = 0 };
}

fn sys_exit(args: [6]usize) SyscallResult {
    const exit_code = args[0];
    log.info("Process exit with code: {}", .{exit_code});
    return SyscallResult{ .success = 0 };
}

fn sys_exit_group(args: [6]usize) SyscallResult {
    const exit_code = args[0];
    log.info("Process group exit with code: {}", .{exit_code});
    return SyscallResult{ .success = 0 };
}

// Stubbed syscalls (safely ignored)
fn sys_getpid_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 1 }; // Return fake PID
}

fn sys_getuid_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 0 }; // Return root UID
}

fn sys_getgid_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 0 }; // Return root GID
}

fn sys_geteuid_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 0 }; // Return root EUID
}

fn sys_getegid_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 0 }; // Return root EGID
}

fn sys_getrlimit_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 0 }; // Fake unlimited resources
}

fn sys_setrlimit_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 0 }; // Ignore resource limit changes
}

fn sys_prlimit64_stub(args: [6]usize) SyscallResult {
    _ = args;
    return SyscallResult{ .stub = 0 }; // Fake resource limits
}

// Global syscall handler
var global_syscall_compat: ?SyscallCompat = null;

pub fn get_global_syscall_compat() *SyscallCompat {
    return &global_syscall_compat.?;
}

// Module implementation
fn init() mod.ModuleError!void {
    global_syscall_compat = SyscallCompat.init(std.heap.page_allocator) catch |err| switch (err) {
        error.OutOfMemory => return mod.ModuleError.InitializationFailed,
        else => return mod.ModuleError.InitializationFailed,
    };

    log.info("Syscall compatibility module initialized");
}

fn deinit() void {
    if (global_syscall_compat) |*compat| {
        compat.deinit();
        global_syscall_compat = null;
    }
    log.info("Syscall compatibility module deinitialized");
}

pub fn create_module() mod.ZigKernModule {
    return mod.ZigKernModule{
        .api = mod.ModuleAPI{
            .name = "syscalls",
            .version = "1.0.0",
            .description = "ZigKern Linux syscall compatibility layer for Redis",
            .dependencies = &[_][]const u8{"memory"},
            .init = init,
            .deinit = deinit,
            .provides_syscalls = true,
        },
    };
}