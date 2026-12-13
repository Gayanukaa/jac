import from c { def getenv(name: str) -> int;  }
import from c { def strlen(pointer: int) -> u64;  }
import from c { def memcpy(target: bytes, source: int, length: u64) -> int;  }
import from c { def malloc(size: int) -> int;  }
import from c { def free(pointer: int);  }
import from ntdll { def RtlGetVersion(info: int) -> i32;  }
import from kernel32 {
    def GetComputerNameExW(kind: i32, buffer: int, size: int) -> i32;
}
import from kernel32 {
    def WideCharToMultiByte(
        codepage: i32,
        flags: i32,
        wide: int,
        wide_length: i32,
        out: int,
        out_size: i32,
        default_char: int,
        used_default: int
    ) -> i32;
}

glob _PLAT_OSV: int = malloc(284),
     _PLAT_CLIENT: list[tuple[int, str]] = [
         (1001000000, "post11"),
         (1000022000, "11"),
         (604000000, "10")
     ],
     _PLAT_SERVER: list[tuple[int, str]] = [
         (1001000000, "post2025Server"),
         (1000026100, "2025Server"),
         (1000020348, "2022Server"),
         (1000017763, "2019Server"),
         (604000000, "2016Server")
     ];

def:pub plat_uname_ok -> bool;

def _c_str(address: int) -> str;

def _env(name: str) -> str;

def _osv(offset: int) -> int;

def:pub plat_sysname -> str;

def:pub plat_nodename -> str;

def:pub plat_release -> str;

def:pub plat_version -> str;

def:pub plat_machine -> str;

def:pub plat_uname_p -> str;

def:pub plat_libc_name -> str;

def:pub plat_libc_version -> str;

def:pub plat_arch_bits -> str;

def:pub plat_arch_linkage -> str;

def:pub plat_macos_release -> str;
