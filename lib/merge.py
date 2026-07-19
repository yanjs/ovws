#!/usr/bin/env python3
"""merge.py — ovws merge helper: diff upper vs lower, list changes, apply on confirm."""

import argparse
import os
import shutil
import stat
import sys


def walk_upper(lower_root: str, upper_root: str):
    """
    Walk the upper directory and classify each entry relative to lower.
    Returns:
      new: files that exist only in upper
      modified: files that differ between upper and lower
      deleted: whiteout entries (c 0:0) or files present only in lower
    """
    new_files = []
    modified_files = []
    deleted_files = []

    lower_root = os.path.realpath(lower_root)
    upper_root = os.path.realpath(upper_root)

    # Walk upper
    for dirpath, dirnames, filenames in os.walk(upper_root):
        rel_dir = os.path.relpath(dirpath, upper_root)
        if rel_dir == ".":
            rel_dir = ""

        # Check for directories that don't exist in lower
        for d in list(dirnames):
            rel = os.path.join(rel_dir, d) if rel_dir else d
            lower_path = os.path.join(lower_root, rel)

            # Check if it's a whiteout (character device 0:0)
            upper_path = os.path.join(dirpath, d)
            if _is_whiteout(upper_path):
                dirnames.remove(d)
                if os.path.exists(lower_path):
                    deleted_files.append(rel + "/")
                continue

            if not os.path.exists(lower_path):
                new_files.append(rel + "/")

        # Check files
        for f in filenames:
            rel = os.path.join(rel_dir, f) if rel_dir else f
            upper_path = os.path.join(dirpath, f)
            lower_path = os.path.join(lower_root, rel)

            # Whiteout
            if _is_whiteout(upper_path):
                if os.path.exists(lower_path):
                    deleted_files.append(rel)
                continue

            if not os.path.exists(lower_path):
                new_files.append(rel)
            else:
                if _files_differ(upper_path, lower_path):
                    modified_files.append(rel)

    # Walk lower to detect directories that were fully removed in upper
    # (handled by whiteout dirs or by noting that upper dir doesn't exist)
    for dirpath, dirnames, filenames in os.walk(lower_root):
        rel_dir = os.path.relpath(dirpath, lower_root)
        if rel_dir == ".":
            rel_dir = ""

        upper_dir = os.path.join(upper_root, rel_dir) if rel_dir else upper_root
        if not os.path.exists(upper_dir):
            # The entire directory was deleted in upper (has whiteout covering it)
            if rel_dir:
                deleted_files.append(rel_dir + "/")
            # Don't walk further into this directory
            dirnames.clear()
            filenames.clear()
            continue

        # Check for dir deletions
        for d in list(dirnames):
            rel = os.path.join(rel_dir, d) if rel_dir else d
            upper_d = os.path.join(upper_root, rel)
            if not os.path.exists(upper_d) and not _is_whiteout(os.path.join(upper_root, "..", d)):
                # upper doesn't have this dir - check if it's deleted via whiteout
                upper_parent = os.path.join(upper_root, rel_dir) if rel_dir else upper_root
                whiteout_path = os.path.join(upper_parent, d)
                if os.path.exists(whiteout_path) and _is_whiteout(whiteout_path):
                    deleted_files.append(rel + "/")
                    dirnames.remove(d)

    return sorted(set(new_files)), sorted(set(modified_files)), sorted(set(deleted_files))


def _is_whiteout(path: str) -> bool:
    """Check if path is a whiteout (character device 0:0)."""
    try:
        st = os.lstat(path)
        return stat.S_ISCHR(st.st_mode) and os.major(st.st_rdev) == 0 and os.minor(st.st_rdev) == 0
    except OSError:
        return False


def _files_differ(upper: str, lower: str) -> bool:
    """Check if two files have different content or metadata."""
    try:
        su = os.lstat(upper)
        sl = os.lstat(lower)
    except OSError:
        return True

    # Different type
    if stat.S_IFMT(su.st_mode) != stat.S_IFMT(sl.st_mode):
        return True

    # Symlinks: compare targets
    if stat.S_ISLNK(su.st_mode):
        return os.readlink(upper) != os.readlink(lower)

    # Regular files: compare size first, then content
    if su.st_size != sl.st_size:
        return True

    # Same size: use cmp for content comparison
    if su.st_size > 0:
        with open(upper, 'rb') as fu, open(lower, 'rb') as fl:
            # Compare in chunks
            bufsiz = 65536
            while True:
                bu = fu.read(bufsiz)
                bl = fl.read(bufsiz)
                if bu != bl:
                    return True
                if not bu:
                    break

    return False


def _collect_all(lower_root, dirpath, filenames, target, rel_dir):
    """Recursively collect all paths under a deleted directory."""
    for f in filenames:
        rel = os.path.join(rel_dir, f) if rel_dir else f
        target.append(rel)
    # Subdirectories would be walked by os.walk


# ─── Apply ────────────────────────────────────────────────────

def apply_merge(lower_root: str, upper_root: str, files_to_copy, files_to_delete):
    """Apply the merge: copy new/modified, delete whiteout'd files."""
    for rel in files_to_copy:
        src = os.path.join(upper_root, rel)
        dst = os.path.join(lower_root, rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        if os.path.islink(src):
            link_target = os.readlink(src)
            if os.path.exists(dst) or os.path.islink(dst):
                os.remove(dst)
            os.symlink(link_target, dst)
        elif os.path.isdir(src):
            os.makedirs(dst, exist_ok=True)
            shutil.copystat(src, dst)
        else:
            shutil.copy2(src, dst, follow_symlinks=False)

    for rel in files_to_delete:
        path = os.path.join(lower_root, rel)
        if os.path.exists(path) or os.path.islink(path):
            if os.path.isdir(path) and not os.path.islink(path):
                shutil.rmtree(path)
            else:
                os.remove(path)


# ─── Lock ─────────────────────────────────────────────────────

LOCK_FILE_PATH = None


def acquire_lock(lock_path: str) -> bool:
    """Try to acquire an exclusive lock. Return True if acquired."""
    global LOCK_FILE_PATH
    try:
        fd = os.open(lock_path, os.O_CREAT | os.O_WRONLY | os.O_EXCL, 0o644)
        os.close(fd)
        LOCK_FILE_PATH = lock_path
        return True
    except FileExistsError:
        return False


def release_lock():
    global LOCK_FILE_PATH
    if LOCK_FILE_PATH and os.path.exists(LOCK_FILE_PATH):
        try:
            os.remove(LOCK_FILE_PATH)
        except OSError:
            pass
        LOCK_FILE_PATH = None


# ─── Main ─────────────────────────────────────────────────────

def main():
    parser = argparse.ArgumentParser(description="ovws merge: merge overlay upper into lower")
    parser.add_argument("--lower", required=True, help="Lower directory (host root)")
    parser.add_argument("--upper", required=True, help="Upper directory (overlay changes)")
    parser.add_argument("--lock-dir", help="Directory for lock file (default: upper's parent)")
    parser.add_argument("--yes", "-y", action="store_true", help="Skip confirmation")
    args = parser.parse_args()

    lower = os.path.realpath(args.lower)
    upper = os.path.realpath(args.upper)

    if not os.path.isdir(lower):
        print(f"Error: lower directory not found: {lower}", file=sys.stderr)
        sys.exit(1)
    if not os.path.isdir(upper):
        print(f"Error: upper directory not found: {upper}", file=sys.stderr)
        sys.exit(1)

    # Lock
    lock_dir = args.lock_dir or os.path.dirname(upper)
    lock_path = os.path.join(lock_dir, ".merge.lock")
    if not acquire_lock(lock_path):
        print(f"Error: another merge is in progress (lock: {lock_path})", file=sys.stderr)
        sys.exit(1)

    try:
        # Diff
        print("Scanning changes...")
        new_files, modified_files, deleted_files = walk_upper(lower, upper)

        # Summary
        print(f"\nChanges to apply:")
        for f in new_files:
            print(f"  [new]     {f}")
        for f in modified_files:
            print(f"  [update]  {f}")
        for f in deleted_files:
            print(f"  [delete]  {f}")

        total = len(new_files) + len(modified_files) + len(deleted_files)
        print(f"\nTotal: {total} changes ({len(new_files)} new, {len(modified_files)} modified, {len(deleted_files)} deleted)")

        if total == 0:
            print("Nothing to merge.")
            sys.exit(0)

        # Confirm
        if not args.yes:
            try:
                reply = input("Apply changes? [y/N] ").strip().lower()
            except (EOFError, KeyboardInterrupt):
                print("")
                reply = "n"
            if reply != "y":
                print("Merge cancelled.")
                sys.exit(1)

        # Apply
        apply_merge(lower, upper, new_files + modified_files, deleted_files)
        print("Merge complete.")
    finally:
        release_lock()


if __name__ == "__main__":
    main()
