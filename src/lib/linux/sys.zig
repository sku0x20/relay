// Linux libc bindings. Only what relay needs.

const builtin = @import("builtin");

pub extern "c" fn close(fd: c_int) c_int;
pub extern "c" fn write(fd: c_int, buf: *const anyopaque, len: usize) isize;
pub extern "c" fn socket(domain: c_int, kind: c_int, protocol: c_int) c_int;
pub extern "c" fn bind(fd: c_int, addr: *const anyopaque, len: u32) c_int;
pub extern "c" fn listen(fd: c_int, backlog: c_int) c_int;
pub extern "c" fn accept(fd: c_int, addr: ?*anyopaque, len: ?*u32) c_int;
pub extern "c" fn accept4(fd: c_int, addr: ?*anyopaque, len: ?*u32, flags: c_int) c_int;
pub extern "c" fn connect(fd: c_int, addr: *const anyopaque, len: u32) c_int;
pub extern "c" fn send(fd: c_int, buf: [*]const u8, len: usize, flags: c_int) isize;
pub extern "c" fn recv(fd: c_int, buf: [*]u8, len: usize, flags: c_int) isize;
pub extern "c" fn setsockopt(fd: c_int, level: c_int, name: c_int, value: *const anyopaque, len: u32) c_int;
pub extern "c" fn getsockopt(fd: c_int, level: c_int, name: c_int, value: *anyopaque, len: *u32) c_int;
pub extern "c" fn fcntl(fd: c_int, cmd: c_int, ...) c_int;
pub extern "c" fn getsockname(fd: c_int, addr: *anyopaque, len: *u32) c_int;
pub extern "c" fn sendto(fd: c_int, buf: [*]const u8, len: usize, flags: c_int, addr: *const anyopaque, addr_len: u32) isize;
pub extern "c" fn recvfrom(fd: c_int, buf: [*]u8, len: usize, flags: c_int, addr: ?*anyopaque, addr_len: ?*u32) isize;
pub extern "c" fn epoll_create1(flags: c_int) c_int;
pub extern "c" fn epoll_ctl(epfd: c_int, op: c_int, fd: c_int, event: ?*const EpollEvent) c_int;
pub extern "c" fn epoll_wait(epfd: c_int, events: [*]EpollEvent, max_events: c_int, timeout_ms: c_int) c_int;
pub extern "c" fn eventfd(initial: c_uint, flags: c_int) c_int;
pub extern "c" fn signal(sig: c_int, handler: ?SIG.Handler) ?SIG.Handler;
pub extern "c" fn getrlimit(resource: c_int, limit: *Rlimit) c_int;
pub extern "c" fn setrlimit(resource: c_int, limit: *const Rlimit) c_int;
pub extern "c" fn ualarm(usecs: c_uint, interval: c_uint) c_uint;

// --- fcntl ---

pub const F = struct {
    pub const GETFL: c_int = 3; // F_GETFL
    pub const SETFL: c_int = 4; // F_SETFL
};

pub const O = struct {
    pub const NONBLOCK: c_int = 0x800; // O_NONBLOCK
};

// --- Limits ---

pub const Rlimit = extern struct {
    cur: u64,
    max: u64,
};

pub const RLIMIT = struct {
    pub const NOFILE: c_int = 7; // RLIMIT_NOFILE
};

// --- Sockets ---

pub const AF = struct {
    pub const INET: c_int = 2; // AF_INET
};

pub const SOL = struct {
    pub const SOCKET: c_int = 1; // SOL_SOCKET
};

pub const SO = struct {
    pub const KEEPALIVE: c_int = 9; // SO_KEEPALIVE
};

pub const IPPROTO = struct {
    pub const TCP: c_int = 6; // IPPROTO_TCP
};

pub const TCP = struct {
    pub const KEEPIDLE: c_int = 4; // TCP_KEEPIDLE
    pub const KEEPINTVL: c_int = 5; // TCP_KEEPINTVL
    pub const KEEPCNT: c_int = 6; // TCP_KEEPCNT
};

pub const INADDR = struct {
    pub const LOOPBACK: u32 = 0x7f000001; // INADDR_LOOPBACK
};

/// IPv4 address; `port` and `addr` are in network byte order.
pub const SockaddrIn = extern struct {
    family: u16 = AF.INET,
    port: u16,
    addr: u32,
    zero: [8]u8 = @splat(0),
};

pub const SOCK = struct {
    pub const STREAM: c_int = 1; // SOCK_STREAM
    pub const DGRAM: c_int = 2; // SOCK_DGRAM
    pub const NONBLOCK: c_int = 0x800; // SOCK_NONBLOCK
};

/// Largest `listen` backlog: the kernel reads a negative one as a huge number and lowers it to `net.core.somaxconn`.
pub const BACKLOG_MAX: c_int = -1;

pub const MSG = struct {
    pub const NOSIGNAL: c_int = 0x4000; // MSG_NOSIGNAL
};

// --- epoll ---

/// The kernel packs this struct on x86_64 only, so it is 12 bytes there and 16 on other CPUs.
pub const EpollEvent = extern struct {
    events: u32,
    data: u64 align(if (builtin.cpu.arch == .x86_64) 4 else 8),
};

pub const EPOLL = struct {
    pub const CTL_ADD: c_int = 1; // EPOLL_CTL_ADD
    pub const CTL_DEL: c_int = 2; // EPOLL_CTL_DEL
    pub const CTL_MOD: c_int = 3; // EPOLL_CTL_MOD
    pub const IN: u32 = 0x001; // EPOLLIN
    pub const OUT: u32 = 0x004; // EPOLLOUT
    pub const ET: u32 = 0x80000000; // EPOLLET
};

// --- Signals ---

pub const SIG = struct {
    pub const Handler = *const fn (c_int) callconv(.c) void;
    pub const DFL: ?Handler = null; // SIG_DFL
    pub const ALRM: c_int = 14; // SIGALRM
};

// --- Errors ---

extern "c" fn __errno_location() *c_int;

pub const E = enum(c_int) {
    SUCCESS = 0,
    NOENT = 2,
    INTR = 4,
    BADF = 9,
    AGAIN = 11,
    EXIST = 17,
    NFILE = 23,
    MFILE = 24,
    PIPE = 32,
    ADDRINUSE = 98,
    CONNRESET = 104,
    NOBUFS = 105,
    TIMEDOUT = 110,
    _,
};

/// Errno of the last call if `rc` is -1, else `.SUCCESS`.
pub fn errno(rc: anytype) E {
    return if (rc == -1) @fromBackingInt(@intCast(__errno_location().*)) else .SUCCESS;
}
