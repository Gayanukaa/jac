"""PE fixture: sqlite3, which a Windows link imports from the system winsqlite3.dll."""

import sqlite3;

with entry {
    c = sqlite3.connect(":memory:");
    print(c.execute("select 1+1").fetchone());
}
