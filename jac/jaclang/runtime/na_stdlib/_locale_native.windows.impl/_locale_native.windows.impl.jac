impl loc_categories -> list[int] {
    out: list[int] = [];
    out.append(_LC_CTYPE);
    out.append(_LC_NUMERIC);
    out.append(_LC_TIME);
    out.append(_LC_COLLATE);
    out.append(_LC_MONETARY);
    out.append(_LC_MESSAGES);
    out.append(_LC_ALL);
    return out;
}


impl _loc_known(category: int) -> bool {
    return category >= _LC_ALL and category <= _LC_TIME;
}


impl _loc_wide(wide: int) -> str {
    size = WideCharToMultiByte(i32(65001), i32(0), wide, i32(-1), 0, i32(0), 0, 0);
    if size <= 0 {
        return "";
    }
    buf: int = malloc(int(size));
    WideCharToMultiByte(i32(65001), i32(0), wide, i32(-1), buf, size, 0, 0);
    text: str = strdup(buf);
    free(buf);
    return text;
}


impl loc_query(category: int) -> str {
    if not _loc_known(category) {
        return "";
    }
    p: int = setlocale(i32(category), 0);
    if p == 0 {
        return "";
    }
    return strdup(p);
}


impl loc_set(category: int, name: str) -> str {
    if not _loc_known(category) {
        return "";
    }
    p: int = setlocale(i32(category), strstr(name, ""));
    if p == 0 {
        return "";
    }
    return strdup(p);
}


impl loc_conv_str(index: int) -> str {
    base: int = localeconv();
    if base == 0 {
        return "";
    }
    if index == 2 or index == 7 {
        p: int = __mem_load_i64(base + index * 8);
        if p == 0 {
            return "";
        }
        return strdup(p);
    }
    slot: int = index - (1 if index > 2 else 0) - (1 if index > 7 else 0);
    wide: int = __mem_load_i64(base + 88 + slot * 8);
    if wide == 0 {
        return "";
    }
    return _loc_wide(wide);
}


impl loc_conv_char(index: int) -> int {
    base: int = localeconv();
    if base == 0 {
        return 127;
    }
    word: int = __mem_load_i64(base + 80 + (index // 8) * 8);
    return (word >> ((index % 8) * 8)) & 255;
}


impl loc_codeset -> str {
    return "cp" + str(int(GetACP()));
}


impl loc_strcoll(a: str, b: str) -> int {
    return int(strcoll(a, b));
}


impl loc_strxfrm(src: str) -> str {
    probe: bytes = b"\x00";
    need: int = int(strxfrm(probe, src, u64(0)));
    buf: bytes = b"\x00" * (need + 1);
    strxfrm(buf, src, u64(need + 1));
    return buf[0:need].decode();
}
