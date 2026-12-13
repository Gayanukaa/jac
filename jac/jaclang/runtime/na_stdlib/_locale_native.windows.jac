import from c { def setlocale(category: i32, locale: int) -> int;  }
import from c { def localeconv -> int;  }
import from c { def strcoll(a: str, b: str) -> i32;  }
import from c { def strxfrm(dest: bytes, src: str, n: u64) -> u64;  }
import from c { def strdup(s: int) -> str;  }
import from c { def strstr(haystack: str, needle: str) -> int;  }
import from c { def malloc(size: int) -> int;  }
import from c { def free(pointer: int);  }
import from kernel32 { def GetACP -> u32;  }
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

glob _LC_CTYPE: int = 2,
     _LC_NUMERIC: int = 4,
     _LC_TIME: int = 5,
     _LC_COLLATE: int = 1,
     _LC_MONETARY: int = 3,
     _LC_MESSAGES: int = 6,
     _LC_ALL: int = 0;


def:pub loc_categories -> list[int];


def _loc_known(category: int) -> bool;


def _loc_wide(wide: int) -> str;


def:pub loc_query(category: int) -> str;


def:pub loc_set(category: int, name: str) -> str;


def:pub loc_conv_str(index: int) -> str;


def:pub loc_conv_char(index: int) -> int;


def:pub loc_codeset -> str;


def:pub loc_strcoll(a: str, b: str) -> int;


def:pub loc_strxfrm(src: str) -> str;
