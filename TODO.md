# TODO

## Close a socket from another thread

For now, `close` may only be called on the loop's thread. From another thread, `close` can return while the loop is still using the socket, and freeing the socket then is a use-after-free:

1. The loop is inside the socket's callback when `close` is called.
2. `wait` has just returned an event for the socket, but the loop has not recorded the batch yet, so there is nothing to remove.

A mutex around the batch is not enough. It does not cover the first case, and holding it during callbacks does not cover the second.

Idea: when `close` comes from another thread, close the FD, wake the loop, and wait until the loop has finished its current batch. The waiting goes inside the loop's remove callback, so the `UdpSocket` and `EventQueue` interfaces stay the same.

Decided: `close` waits, and developers must not call it while holding a lock that a callback also takes. The callback would wait for the lock while `close` waits for the callback, and both would be stuck forever. Take the socket out of the shared data under the lock, unlock, then close it. Locks inside callbacks are fine otherwise, for example to push a datagram to a queue that a worker thread reads.

The library cannot check this, so when this is built, write the rule in the doc comment of `UdpSocket.close`.

The relay does not need any of this as long as both ends of a pipe are on the same loop.
