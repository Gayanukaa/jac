import from "libdl.so.2" {
    def dlopen(filename: str, flags: i32) -> int;  def dlsym(
        handle: int, symbol: str
    ) -> int;  def dlerror -> int;
}
import from c { def strdup(s: int) -> str;  def __jac_platform_id -> i32;  }

glob RTLD_NOW: int = 2,
     RTLD_GLOBAL: int = 256,
     SHLIB_EXT: str = ".dll" if int(__jac_platform_id()) == 2 else ".so";

def:pub dl_error -> str;
