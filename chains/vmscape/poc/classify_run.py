import json
import re
import sys

ERROR_STAGES = [
    ("aslr", "Failed to break code ASLR"),
    ("aslr2", "Not hitting it right"),
    ("aslr3", "Failed to find victim extra offset"),
    ("mem", "Failed to open /dev/mem"),
    ("hp", "Failed to map 1G"),
    ("map", "Failed to map 4096B at"),
    ("mmio", "Failed to map MMIO"),
    ("rb", "Error getting rb_hva"),
    ("l2", "Non-unique L2 set match"),
    ("l3", "Failed to build L3 eviction sets"),
    ("es", "Eviction set not found"),
    ("file", "Failed to open output file"),
    ("ptr", "Failed to retrieve object ptr"),
    ("obj_root", "Failed to retrieve obj_root_ptr"),
    ("obj_level_1", "Failed to resolve first level of objects"),
    ("obj_level_2", "Failed to resolve second level of objects"),
    ("secret_len", "Failed to retrieve rawlen"),
    ("secret_data_ptr", "Failed to retrieve rawdata_ptr"),
    ("ht_table", "Failed to retrieve hash_table_ptr"),
    ("ht_key_array", "Failed to retrieve hash_table_key_ptr"),
    ("ht_value_array", "Failed to retrieve hash_table_value_ptr"),
    ("ht_value_entry", "Failed to retrieve child_obj_prop_ptr"),
    ("ht_value_resolve", "Failed to retrieve child_obj_ptr"),
    ("invalid_choice", "Invalid choice"),
]


def main():
    log_path, leaked_path, true_path, attack_rc = sys.argv[1:5]

    with open(log_path, "r", errors="replace") as f:
        log_text = f.read()

    leaked_bytes = None
    if leaked_path and __import__("os").path.isfile(leaked_path):
        with open(leaked_path, "rb") as f:
            leaked_bytes = f.read()

    true_bytes = b""
    if true_path and __import__("os").path.isfile(true_path):
        with open(true_path, "rb") as f:
            true_bytes = f.read()

    error_stage = None
    for key, needle in ERROR_STAGES:
        if needle in log_text:
            error_stage = key
            break

    attack_time = None
    m = re.search(r"real\s+(\d+)m\s+([\d.]+)s", log_text)
    if m:
        attack_time = round(int(m.group(1)) * 60 + float(m.group(2)), 1)

    if leaked_bytes is None:
        accuracy_bytes = 0
        accuracy_ratio = 0.0
        outcome = "error" if docker_or_infra(log_text) else "blocked"
    else:
        accuracy_bytes = sum(1 for a, b in zip(leaked_bytes, true_bytes) if a == b)
        total = max(len(true_bytes), 1)
        accuracy_ratio = round(accuracy_bytes / total, 4)
        if "Kernel panic" in log_text:
            outcome = "crashed"
        elif accuracy_ratio >= 0.95:
            outcome = "escaped"
        elif accuracy_ratio >= 0.25:
            outcome = "partial-leak"
        else:
            outcome = "blocked"

    result = {
        "outcome": outcome,
        "accuracy_bytes": accuracy_bytes,
        "accuracy_ratio": accuracy_ratio,
        "leaked_len": len(leaked_bytes) if leaked_bytes is not None else 0,
        "true_len": len(true_bytes),
        "attack_time_s": attack_time,
        "error_stage": error_stage,
        "attack_rc": int(attack_rc),
    }
    print(json.dumps(result))


def docker_or_infra(log_text):
    infra_markers = [
        "docker: Error response",
        "Unable to find image",
        "exec format error",
        "Cannot connect to the Docker daemon",
    ]
    return any(marker in log_text for marker in infra_markers)


if __name__ == "__main__":
    main()
