# TODO

## Close a socket from another thread

For now, `close` may only be called on the loop's thread. From another thread, `close` can return while the loop is still using the socket, and freeing the socket then is a use-after-free:

1. The loop is inside the socket's callback when `close` is called.
2. `wait` has just returned an event for the socket, but the loop has not recorded the batch yet, so there is nothing to remove.

A mutex around the batch is not enough. It does not cover the first case, and holding it during callbacks does not cover the second.

Idea: when `close` comes from another thread, close the FD, wake the loop, and wait until the loop has finished its current batch. The waiting goes inside the loop's remove callback, so the `UdpSocket` and `EventQueue` interfaces stay the same.

Open question: this deadlocks if a callback is itself waiting for the thread that called `close`. If that is not acceptable, `close` has to return at once and report later through something like `onClosed`, which changes the `UdpSocket` interface.
