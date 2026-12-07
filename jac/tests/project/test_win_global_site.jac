"""The global Python site is where `jac install --global` puts packages.
On Windows site.getsitepackages() lists the prefix first, then Lib\\site-packages."""

import types;
import from pathlib { Path }
import from unittest.mock { patch }
import jaclang.project.tool_paths as tool_paths;

glob PREFIX: str = "C:\\jac\\python",
     WIN_SITES: list[str] = [PREFIX, PREFIX + "\\Lib\\site-packages"],
     POSIX_SITES: list[str] = ["/opt/jac/python/lib/python3.14/site-packages"];

def global_site_on(os_name: str, sites: list[str]) -> Path | None {
    fake_os = types.SimpleNamespace(name=os_name);
    with patch.object(tool_paths, "os", fake_os), patch.object(
        tool_paths.site, "getsitepackages", return_value=sites
    ) {
        return tool_paths.python_global_site();
    }
}

test "the windows global site is the prefix's Lib site-packages, not the prefix" {
    assert global_site_on("nt", WIN_SITES) == Path(WIN_SITES[1]);
}

test "a posix global site is the first site-packages entry" {
    assert global_site_on("posix", POSIX_SITES) == Path(POSIX_SITES[0]);
}
