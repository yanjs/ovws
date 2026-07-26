#!/usr/bin/env python3
"""merge.py — ovws merge helper: diff upper vs lower, list changes, apply on confirm."""

import argparse
import fcntl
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
      deleted: whiteout entries (c 0:0)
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

    # Different type — caller should refuse; still report as differ for listing
    if stat.S_IFMT(su.st_mode) != stat.S_IFMT(sl.st_mode):
        return True

    # Symlinks: compare targets
    if stat.S_ISLNK(su.st_mode):
        return os.readlink(upper) != os.readlink(lower)

    # Mode bits (metadata-only changes)
    if stat.S_IMODE(su.st_mode) != stat.S_IMODE(sl.st_mode):
        return True

    # Regular files: compare size first, then content
    if not stat.S_ISREG(su.st_mode):
        return False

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


def find_type_conflicts(lower_root: str, upper_root: str):
    """Paths where upper and lower both exist but inode types differ (req 4.7.1.4)."""
    lower_root = os.path.realpath(lower_root)
    upper_root = os.path.realpath(upper_root)
    conflicts = []

    for dirpath, dirnames, filenames in os.walk(upper_root):
        rel_dir = os.path.relpath(dirpath, upper_root)
        if rel_dir == ".":
            rel_dir = ""
        for name in list(dirnames) + list(filenames):
            rel = os.path.join(rel_dir, name) if rel_dir else name
            upper_path = os.path.join(dirpath, name)
            lower_path = os.path.join(lower_root, rel)
            if _is_whiteout(upper_path):
                continue
            if not (os.path.lexists(lower_path)):
                continue
            try:
                su = os.lstat(upper_path)
                sl = os.lstat(lower_path)
            except OSError:
                continue
            if stat.S_IFMT(su.st_mode) != stat.S_IFMT(sl.st_mode):
                conflicts.append(rel)
    return sorted(set(conflicts))


def preflight_apply(lower_root: str, upper_root: str, files_to_copy, files_to_delete):
    """Refuse apply if any copy target has an incompatible existing type (req 4.7.1.5)."""
    for rel in files_to_copy:
        src = os.path.join(upper_root, rel.rstrip("/"))
        dst = os.path.join(lower_root, rel.rstrip("/"))
        parent = os.path.dirname(dst)
        if parent and os.path.lexists(parent) and not os.path.isdir(parent):
            raise RuntimeError(f"type conflict: parent not a directory: {rel}")
        if not os.path.lexists(dst):
            continue
        if _is_whiteout(src):
            continue
        try:
            su = os.lstat(src)
            sl = os.lstat(dst)
        except OSError as e:
            raise RuntimeError(f"preflight failed for {rel}: {e}") from e
        if stat.S_IFMT(su.st_mode) != stat.S_IFMT(sl.st_mode):
            raise RuntimeError(f"type conflict: {rel}")
    for rel in files_to_delete:
        path = os.path.join(lower_root, rel.rstrip("/"))
        if os.path.lexists(path):
            # deletion is always type-safe
            pass


# ─── Apply ────────────────────────────────────────────────────

def apply_merge(lower_root: str, upper_root: str, files_to_copy, files_to_delete):
    """Apply the merge: copy new/modified, delete whiteout'd files."""
    preflight_apply(lower_root, upper_root, files_to_copy, files_to_delete)

    for rel in files_to_copy:
        src = os.path.join(upper_root, rel)
        dst = os.path.join(lower_root, rel)
        parent = os.path.dirname(dst)
        if parent:
            os.makedirs(parent, exist_ok=True)
        if os.path.islink(src):
            link_target = os.readlink(src)
            if os.path.lexists(dst):
                os.remove(dst)
            os.symlink(link_target, dst)
        elif os.path.isdir(src):
            os.makedirs(dst, exist_ok=True)
            shutil.copystat(src, dst, follow_symlinks=False)
        else:
            shutil.copy2(src, dst, follow_symlinks=False)
            # ensure mode from upper (copy2 usually does; keep explicit for metadata-only)
            os.chmod(dst, stat.S_IMODE(os.lstat(src).st_mode), follow_symlinks=False)

    for rel in files_to_delete:
        path = os.path.join(lower_root, rel)
        if os.path.exists(path) or os.path.islink(path):
            if os.path.isdir(path) and not os.path.islink(path):
                shutil.rmtree(path)
            else:
                os.remove(path)


# ─── Lock (flock: auto-released on process exit; no stale O_EXCL files) ──

LOCK_FD = None


def acquire_lock(lock_path: str) -> bool:
    """Try to acquire an exclusive flock. Return True if acquired."""
    global LOCK_FD
    fd = os.open(lock_path, os.O_CREAT | os.O_RDWR, 0o644)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        os.close(fd)
        return False
    LOCK_FD = fd
    return True


def release_lock():
    global LOCK_FD
    if LOCK_FD is not None:
        try:
            fcntl.flock(LOCK_FD, fcntl.LOCK_UN)
        except OSError:
            pass
        try:
            os.close(LOCK_FD)
        except OSError:
            pass
        LOCK_FD = None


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

        conflicts = find_type_conflicts(lower, upper)
        if conflicts:
            print("Error: type conflict (file↔directory); refuse merge:", file=sys.stderr)
            for c in conflicts:
                print(f"  {c}", file=sys.stderr)
            sys.exit(1)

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
            # 与成功合入区分：调用方不应删除容器 (req 4.7.5.3)
            sys.exit(2)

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

        # Apply (preflight inside apply_merge refuses incompatible targets before writes)
        try:
            apply_merge(lower, upper, new_files + modified_files, deleted_files)
        except RuntimeError as e:
            print(f"Error: {e}", file=sys.stderr)
            sys.exit(1)
        print("Merge complete.")
    finally:
        release_lock()


if __name__ == "__main__":
    main()
