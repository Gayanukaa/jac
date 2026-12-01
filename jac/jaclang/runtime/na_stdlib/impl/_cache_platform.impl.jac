impl cache_home_rule(
    platform_id: int,
    explicit: str,
    xdg: str,
    home: str,
    local_app_data: str,
    user_profile: str
) -> str {
    windows = platform_id == 2;
    user_home = user_profile if windows else home;
    base = explicit.strip();
    if base != "" {
        tilde = base == "~"
            or base.startswith("~/")
            or (windows and base.startswith("~\\"));
        if tilde and user_home != "" {
            return user_home + base[1:len(base)];
        }
        return base;
    }
    xdg_base = xdg.strip();
    if xdg_base != "" {
        return xdg_base + "/jac";
    }
    if windows {
        if local_app_data != "" {
            return local_app_data + "/jac/cache";
        }
        if user_profile != "" {
            return user_profile + "/AppData/Local/jac/cache";
        }
        return "";
    }
    if home == "" {
        return "";
    }
    if platform_id == 1 {
        return home + "/Library/Caches/jac";
    }
    return home + "/.cache/jac";
}
