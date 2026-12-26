#!/usr/bin/env python3
"""check that both engine argument templates carry the required build policy"""

import argparse
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]

COMMON = {
    "target_os": '"ios"',
    "target_environment": '"device"',
    "target_platform": '"iphoneos"',
    "use_blink": "true",
    "is_debug": "false",
    "dcheck_always_on": "false",
    "is_component_build": "false",
    "is_official_build": "true",
    "use_thin_lto": "false",
    "chrome_pgo_phase": "0",
    "ios_use_browser_engine_kit": "false",
    "ios_stack_profiler_enabled": "false",
    "content_shell_product_name": '"Yoko"',
    "content_shell_version": '"150.0.7871.222"',
    "content_shell_major_version": '"150"',
    "content_shell_crash_reporter": "false",
    "use_crash_key_stubs": "true",
    "v8_enable_sandbox": "false",
    "v8_enable_pointer_compression": "false",
    "cppgc_enable_caged_heap": "false",
    "use_v8_context_snapshot": "false",
    "use_dawn": "false",
    "skia_use_dawn": "false",
    "webnn_use_tflite": "false",
    "webnn_use_litert": "false",
    "enable_pdf": "false",
    "enable_printing": "false",
    "media_use_ffmpeg": "true",
    "proprietary_codecs": "true",
    "ffmpeg_branding": '"Chrome"',
    "media_decode_h264_video_only": "true",
    "angle_enable_gl": "true",
    "chrome_root_store_only": "true",
    "base_test_trace_processor": "false",
    "use_glib": "false",
    "v8_enable_builtins_optimization": "true",
    "enable_backup_ref_ptr_support": "false",
    "cppgc_enable_object_names": "false",
    "optional_trace_events_enabled": "false",
    "angle_enable_platform_trace_events": "false",
    "rtc_disable_trace_events": "true",
    "ios_sdk_path": '"@YOKO_SDK@"',
    "ios_link_sdk_path": '"@YOKO_LINK_SDK@"',
    "ios_crt_dir": '"@YOKO_CRT_DIR@"',
}
SLICES = {
    "armv7": {
        "target_cpu": '"arm"',
        "ios_deployment_target": '"9.0"',
        "ios_link_deployment_target": '"5.0"',
        "ios_emulated_tls": "true",
        "arm_float_abi": '"softfp"',
    },
    "arm64": {
        "target_cpu": '"arm64"',
        "ios_deployment_target": '"9.0"',
        "ios_link_deployment_target": '"7.0"',
        "ios_emulated_tls": "false",
    },
}
# PGO and ordering need their own explicit modes. the remaining names are
# reference-only arguments this patch series does not define
FORBIDDEN = (
    "pgo_data_path",
    "yoko_order_file",
    "content_shell_ios_ui_dir",
    "content_shell_web_tests",
    "ios_position_dependent",
    "ios_thin_lto",
)


def assignments(text):
    found = {}
    for raw in text.splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line or "=" not in line:
            continue
        match = re.match(r"^([A-Za-z0-9_]+)\s*=\s*(.+)$", line)
        if match:
            found[match.group(1)] = match.group(2).strip()
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", help="project root; default is the directory above tools")
    args = parser.parse_args()
    root = Path(args.root).resolve() if args.root else ROOT
    failed = False
    for slice_name, specific in SLICES.items():
        path = root / "args" / ("ios-%s.gn" % slice_name)
        if not path.is_file():
            print("%s is missing" % path, file=sys.stderr)
            failed = True
            continue
        found = assignments(path.read_text(encoding="utf-8"))
        required = dict(COMMON)
        required.update(specific)
        for key, wanted in required.items():
            if found.get(key) != wanted:
                print(
                    "%s: %s is %r, expected %r"
                    % (path, key, found.get(key), wanted),
                    file=sys.stderr,
                )
                failed = True
        for key in FORBIDDEN:
            if key in found:
                print(
                    "%s: %s must be added only by an explicit opt-in mode"
                    % (path, key),
                    file=sys.stderr,
                )
                failed = True
        print("%s: %d assignments checked" % (path.relative_to(root), len(required)))
    if failed:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
