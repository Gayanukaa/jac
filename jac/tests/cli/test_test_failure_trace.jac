"""A failing test's trace shows the user's frames and hides the runner's."""
import os;
import sys;
import from jaclang.testing.test_runner { JacTestResult }

def _frame_in(filename: str, inner: any) -> any {
    scope: dict[str, any] = {"inner": inner};
    exec(compile("def step():\n    inner()\n", filename, "exec"), scope);
    return scope["step"];
}

def _boom {
    raise ValueError("boom");
}

test "a failure trace hides runner and library frames, whatever the path separator" {
    base = os.path.join(os.path.abspath(os.sep), "work");
    shown = [
        os.path.join(base, "proj", "case.py"),
        os.path.join(base, "jaclang", "tests", "probe.py")
    ];
    hidden = [
        os.path.join(base, "jaclang", "runtime", "helper.py"),
        os.path.join(base, ".venv", "lib", "dep.py"),
        os.path.join(base, "python", "site-packages", "pkg", "mod.py"),
        os.path.join(base, "python", "lib", "unittest", "case.py")
    ];
    chain: any = _boom;
    for filename in reversed([shown[0]] + hidden + [shown[1]]) {
        chain = _frame_in(filename, chain);
    }
    try {
        chain();
        testfail("the chain raised nothing");
    } except ValueError {
        trace = JacTestResult()._exc_info_to_string(sys.exc_info(), None);
    }
    for filename in shown {
        assert f"  {filename}:2 in step" in trace , trace;
    }
    for filename in hidden {
        assert filename not in trace , trace;
    }
    assert trace.endswith("E   ValueError: boom") , trace;
}
