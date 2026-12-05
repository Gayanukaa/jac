import from c { def __jac_platform_id -> i32;  }

def:pub platform_cache_home(home: str) -> str;

def:pub windows_cache_home(
    explicit: str, xdg: str, local_app_data: str, user_profile: str
) -> str;
