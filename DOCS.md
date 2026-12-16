# Closing a socket

`close` can be called from any thread. Once it returns, the loop no longer uses the socket, so it can be freed.

From another thread, `close` waits until the loop has finished its current callbacks. So do not call it while holding a lock that a callback also takes: the callback waits for the lock, `close` waits for the callback, and both are stuck forever.

Take the socket out of the shared data under the lock, unlock, then close it.

Locks inside callbacks are fine otherwise, for example to push a datagram to a queue that a worker thread reads.

Not built yet: until it is, call `close` only on the loop's thread, and free the socket only after the loop has finished its current callbacks.
