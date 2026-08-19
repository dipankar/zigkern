// sched.zig - Threading and scheduler framework

const mm = @import("../mm/mm.zig");

// Thread states
pub const ThreadState = enum {
    running,
    ready,
    blocked,
    terminated,
};

// Thread structure
pub const Thread = struct {
    id: u32,
    state: ThreadState,
    stack_pointer: usize,
    stack_base: usize,
    stack_size: usize,
    entry_point: *const fn() void,
    
    // Initialize a new thread
    pub fn init(self: *Thread, id: u32, entry: *const fn() void, stack_size: usize) !void {
        self.id = id;
        self.state = ThreadState.ready;
        self.entry_point = entry;
        self.stack_size = stack_size;
        
        // Allocate stack memory
        if (mm.allocate(stack_size)) |stack| {
            self.stack_base = @intFromPtr(stack.ptr);
            self.stack_pointer = self.stack_base + stack_size; // Stack grows down
            // std.debug.print("Thread {}: Created with {} byte stack\n", .{id, stack_size});
        } else {
            return error.OutOfMemory;
        }
    }
    
    // Start the thread
    pub fn start(self: *Thread) void {
        self.state = ThreadState.running;
        // std.debug.print("Thread {}: Started\n", .{self.id});
        // Call the entry function directly for now
        _ = @call(.auto, self.entry_point, .{});
        // Mark terminated after completion
        self.state = ThreadState.terminated;
    }
    
    // Terminate the thread
    pub fn terminate(self: *Thread) void {
        self.state = ThreadState.terminated;
        // Note: In a bump allocator, we don't actually free memory
        // This would need a proper allocator for production use
        // std.debug.print("Thread {}: Terminated\n", .{self.id});
    }
};

// Simple round-robin scheduler
pub const MAX_THREADS: usize = 32;
pub const RoundRobinScheduler = struct {
    threads: [MAX_THREADS]Thread,
    count: usize,
    current_thread: ?usize,
    next_id: u32,

    pub fn init(_: anytype) RoundRobinScheduler {
        return RoundRobinScheduler{
            .threads = undefined,
            .count = 0,
            .current_thread = null,
            .next_id = 1,
        };
    }

    pub fn create_thread(self: *RoundRobinScheduler, entry: *const fn() void, stack_size: usize) !void {
        if (self.count >= MAX_THREADS) return error.OutOfSpace;
        var thread: Thread = undefined;
        try thread.init(self.next_id, entry, stack_size);
        self.threads[self.count] = thread;
        self.count += 1;
        self.next_id += 1;
    }

    pub fn schedule(self: *RoundRobinScheduler) void {
        if (self.count == 0) return;
        var start_index: usize = 0;
        if (self.current_thread) |current| start_index = current;
        var i: usize = 0;
        while (i < self.count) : (i += 1) {
            const index = (start_index + 1 + i) % self.count;
            if (self.threads[index].state == ThreadState.ready) {
                self.current_thread = index;
                self.threads[index].start();
                return;
            }
        }
        self.current_thread = null;
    }

    pub fn yield(self: *RoundRobinScheduler) void {
        if (self.current_thread) |current| {
            self.threads[current].state = ThreadState.ready;
        }
        self.schedule();
    }
};

// Global scheduler instance
var g_scheduler: ?RoundRobinScheduler = null;
var scheduler_ticks: u32 = 0;
var current_running: ?usize = null;

// Initialize the global scheduler
pub fn init_scheduler(allocator: anytype) void {
    _ = allocator;
    g_scheduler = RoundRobinScheduler.init({});
    scheduler_ticks = 0;
}

// Create a new thread
pub fn create_thread(entry: *const fn() void, stack_size: usize) !void {
    if (g_scheduler) |*scheduler| {
        try scheduler.create_thread(entry, stack_size);
    } else {
        return error.SchedulerNotInitialized;
    }
}

// Yield the current thread
pub fn yield() void {
    if (g_scheduler) |*scheduler| {
        scheduler.yield();
    }
}

// Called from timer interrupt for preemptive scheduling
pub fn schedule_from_interrupt() void {
    scheduler_ticks += 1;

    // Schedule every 10 timer ticks (roughly 100ms with 10ms timer)
    if (scheduler_ticks % 10 == 0) {
        if (g_scheduler) |*scheduler| {
            scheduler.schedule();
        }
    }
}

// Get scheduler statistics
pub fn get_scheduler_stats() SchedulerStats {
    if (g_scheduler) |*scheduler| {
        return SchedulerStats{
            .total_threads = scheduler.count,
            .current_thread = scheduler.current_thread,
            .scheduler_ticks = scheduler_ticks,
        };
    }
    return SchedulerStats{
        .total_threads = 0,
        .current_thread = null,
        .scheduler_ticks = scheduler_ticks,
    };
}

pub const SchedulerStats = struct {
    total_threads: usize,
    current_thread: ?usize,
    scheduler_ticks: u32,
};
