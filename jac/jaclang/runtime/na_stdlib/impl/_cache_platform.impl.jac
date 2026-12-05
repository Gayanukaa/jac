impl platform_cache_home(home: str) -> str {
    if int(__jac_platform_id()) == 1 {
        return home + "/Library/Caches/jac";
    }
    return home + "/.cache/jac";
}

impl windows_cache_home(
    explicit: str, xdg: str, local_app_data: str, user_profile: str
) -> str {
    base = explicit.strip();
    if base != "" {
        tilde = base == "~" or base.startswith("~/") or base.startswith("~\\");
        if tilde and user_profile != "" {
            return user_profile + base[1:len(base)];
        }
        return base;
    }
    xdg_base = xdg.strip();
    if xdg_base != "" {
        return xdg_base + "/jac";
    }
    if local_app_data != "" {
        return local_app_data + "/jac/cache";
    }
    if user_profile != "" {
        return user_profile + "/AppData/Local/jac/cache";
    }
    return "";
}
