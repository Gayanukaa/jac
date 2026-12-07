"""A Windows server keeps accepting after a client resets in the listen queue,
where CPython 3.14's proactor closes the listener (CPython issue 93821)."""

import socket;
import struct;
import sys;
import time;
import urllib.request;
import from unittest { SkipTest }
import from jaclang.server.serving.app { ServingApp }
import from jaclang.server.serving.endpoint { HTTPMethod, JEndPoint }
import from jaclang.server.serving.server { ServingServer }

def _ping -> dict[str, any] {
    return {"ok": True};
}

test "a client reset in the listen queue leaves the windows listener accepting" {
    if sys.platform != "win32" {
        raise SkipTest("the IOCP accept path is Windows-only");
    }
    app = ServingApp();
    app.add_endpoint(JEndPoint(method=HTTPMethod.GET, path='/ping', callback=_ping));
    server = ServingServer(app=app, host='127.0.0.1', port=0);
    stop = server.serve_background();
    try {
        # A busy loop leaves the second connect waiting in the listen queue.
        server._loop.call_soon_threadsafe(time.sleep, 1.0);
        time.sleep(0.2);
        first = socket.create_connection(('127.0.0.1', server.bound_port), timeout=5);
        second = socket.create_connection(('127.0.0.1', server.bound_port), timeout=5);
        second.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('HH', 1, 0));
        second.close();
        time.sleep(1.5);
        resp = urllib.request.urlopen(
            f"http://127.0.0.1:{server.bound_port}/ping", timeout=5
        );
        first.close();
        assert resp.status == 200;
    } finally {
        stop();
    }
}
