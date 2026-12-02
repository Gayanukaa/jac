"""Windows precompile fan-out: shard specs, child relaunch and the memory probe."""

import os;
import sys;
import from tempfile { TemporaryDirectory, gettempdir }
import from unittest.mock { patch }
import from jaclang.cli.workpool { memory_headroom_bytes }
import from jaclang.dist.precompile_bytecode {
    _fan_out_shards,
    _kill_on_close_job,
    _shard_sources
}

test "fan-out specs partition a shard's units without overlap" {
    with TemporaryDirectory() as td {
        files: list[str] = [];
        for (name, size) in [("a", 50), ("b", 10), ("c", 40), ("d", 30), ("e", 20)] {
            path = os.path.join(td, f"{name}.jac");
            with open(path, "w") as f {
                f.write("x" * size);
            }
            files.append(path);
        }
        seen: list[str] = [];
        for k in (1, 2, 3) {
            with patch.dict(os.environ, {"JAC_PRECOMPILE_FANOUT": f"{k}/3"}) {
                part = _shard_sources(files, "JAC_PRECOMPILE_FANOUT");
                assert part is not None;
                seen.extend(part);
            }
        }
        assert sorted(seen) == sorted(files) , seen;
        with patch.dict(os.environ, {"JAC_PRECOMPILE_FANOUT": "4/3"}) {
            assert _shard_sources(files, "JAC_PRECOMPILE_FANOUT") is None;
        }
    }
}

test "fan-out relaunches this process once per shard with its spec" {
    with TemporaryDirectory() as td {
        # Each child writes a file named after its JAC_PRECOMPILE_FANOUT spec.
        script = (
            "import os, sys; "
            "spec = os.environ['JAC_PRECOMPILE_FANOUT']; "
            "open(os.path.join(sys.argv[1], spec.replace('/', 'of')), 'w').close(); "
            "sys.exit(1 if spec == '2/8' else 0)"
        );
        with patch.object(sys, "orig_argv", ["python", "-c", script, td]) {
            _fan_out_shards(2, 20);
        }
        made = sorted(os.listdir(td));
        assert made == sorted([f"{k}of8" for k in range(1, 9)]) , made;
        stem = os.path.join(gettempdir(), f"jac-precompile-fanout-{os.getpid()}-");
        assert os.path.exists(stem + "2of8.log");
        assert not os.path.exists(stem + "1of8.log");
        os.unlink(stem + "2of8.log");
    }
}

test "windows memory headroom is at least half of physical memory" {
    if sys.platform == "win32" {
        import ctypes;
        status = (ctypes.c_ulonglong * 8)();
        status[0] = 64;
        assert getattr(ctypes.windll.kernel32, "GlobalMemoryStatusEx")(status);
        headroom = memory_headroom_bytes("Z:/no/cgroup", "Z:/no/self");
        assert headroom >= int(status[1]) // 2 , (headroom, status[1]);
    }
}

test "closing the fan-out job kills the shards still running" {
    job = _kill_on_close_job();
    if sys.platform != "win32" {
        assert job is None;
        return;
    }
    import ctypes;
    import subprocess;
    assert job is not None;
    proc = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(120)"]);
    try {
        kernel32 = ctypes.windll.kernel32;
        assert getattr(kernel32, "AssignProcessToJobObject")(
            job, int(getattr(proc, "_handle"))
        );
        getattr(kernel32, "CloseHandle")(ctypes.c_void_p(job));
        proc.wait(timeout=30);
    } finally {
        proc.kill();
        proc.wait();
    }
}
