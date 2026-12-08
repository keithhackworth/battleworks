# BW runtime scheduling and lifecycle

## Instruction credit and continuation

Thread-only programs run in ascending thread order until credit is exhausted, a wait suspends execution, the thread finishes or the operation cap is reached. Later conflicting writes win. Unused credit is normally capped at two cycles. A larger next instruction may accumulate its bounded required credit up to 1,024. Reserve worst-case expression cost before starting an instruction and charge only reached operations. CPU exhaustion cannot split ordinary assignments or read/modify/write expressions. Physical observations and explicit waits suspend without repeating earlier calls. An assignment containing a physical wait commits only when the expression finishes. Other threads can change shared variables during the wait.

The server simulation runs at 60 Hz; BW grants CPU at 10 Hz. Each configured bus/thread advances independently in deterministic order, bounded by available ticks and a hard per-cycle operation guard. Waits preserve continuations. Threads share program variables, lifecycle generation, device ownership, and the program’s safety budget.

Explicit waits and accepted scanner acquisitions suspend only the calling stream. A program completes only after all streams finish and accepted device work drains. Stop, death, reset, replacement, and disconnect cancel invocation-owned commands, waits, frames, and inputs. Physical momentum and already released projectiles remain authoritative. The [editor contract](EDITOR.md) governs private draft and undo retention. Private output history resets for a new invocation and rejects late events from older invocations.

The runtime never trusts client timing or source-provided limits. CPU, recursion, container, variable, queue, instruction, and 180-second lifetime guards remain enforced. `BWExecution` is the production evaluator; the legacy facade exists for compatibility and delegates function-bearing programs as documented.

Source/tests: `BWExecution`, `BWRuntime`, `BWFunctionAnalysis`, `BWConfig`; target BWExecution, loops, events, retention, lifecycle, and integration groups.

## Event-enabled execution

Trusted host producers may call `BWController.emitEvent(tank, name, fields)` for a live invocation. Player BW has no event-emission command. Payloads are recursively frozen BW values containing finite numbers, strings, booleans, null, arrays, or dictionaries. Admission rejects cycles, sparse/mixed-key tables, metatables, unsupported values, more than 8 container levels, more than 256 total entries, more than 64 entries per container, or more than 2 KiB. The queue holds 32 pending events and rejects the newest overflow with `eventQueueFull`.

Handlers are registered at compile time with `on_event`. Pending events are FIFO per tank and dispatch at CPU boundaries to the lowest-numbered idle slot. Event-enabled slots share one tank CPU pool. The first runnable slot rotates each cycle, so admission order is FIFO while handler execution order can differ. A handler remains busy during clock, device, and CPU waits. Existing thread-only programs retain their original grants.

Stopping or replacing an invocation discards pending events, active handlers, retained payloads, waits, and device work owned by that invocation. Handler commands retain their device ownership across slot reuse. A handler runtime error stops the VM according to the existing event lifecycle. Host producer order within one simulation step must be stable for deterministic replay.

Event verification covers competing expensive handlers, zero-tick flooding, callback recursion, scanner contention, exactly-once continuation, slot reuse, queue/archive churn, stale generation rejection, disconnect cleanup, and 30/50-tank offline load. Groups 68, 69, and 70 are offline evidence. They do not establish Roblox frame headroom.
