"""PE fixture: a TCP client, whose socket calls a Windows link imports from ws2_32.dll."""

import from socket { create_connection }

with entry {
    s = create_connection(("127.0.0.1", 9));
    s.sendall(b"ping");
    print(len(s.recv(4)));
    s.close();
}
