#!/bin/bash
# req 4.8: container 继承 host /dev — null/zero/urandom/random 可用
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir dev-nodes)

# 若沙箱未能提供字符设备 (mknod 失败), 跳过而非假绿
if ! [ -c /dev/null ] || ! [ -c /dev/zero ] || ! [ -c /dev/urandom ] || ! [ -c /dev/random ]; then
    skip "4.8 host/sandbox 缺少必要字符设备"
    summary
    teardown
    exit_code
    exit $?
fi

auto_container "$box" <<'EOF'
# 4.8.1 /dev/null
if [ -c /dev/null ] && : > /dev/null 2>/dev/null; then
    echo "[NULL=ok]"
else
    echo "[NULL=fail]"
fi
# 4.8.2 /dev/zero
z=$(head -c 8 /dev/zero 2>/dev/null | wc -c)
zt=$(stat -c %F /dev/zero 2>/dev/null || echo missing)
echo "[ZERO_N=$z]"
echo "[ZERO_TYPE=$zt]"
# 4.8.3 /dev/urandom
u=$(head -c 16 /dev/urandom 2>/dev/null | wc -c)
ut=$(stat -c %F /dev/urandom 2>/dev/null || echo missing)
echo "[URAND_N=$u]"
echo "[URAND_TYPE=$ut]"
# 4.8.4 /dev/random
r=$(head -c 8 /dev/random 2>/dev/null | wc -c)
rt=$(stat -c %F /dev/random 2>/dev/null || echo missing)
echo "[RAND_N=$r]"
echo "[RAND_TYPE=$rt]"
exit
EOF
out=$(capture)

assert_contains "4.8.1 /dev/null 可写字符设备" "[NULL=ok]" "$out"
assert_contains "4.8.2 /dev/zero 可读" "[ZERO_N=8]" "$out"
assert_contains "4.8.2 /dev/zero 为字符设备" "character special file" "$(echo "$out" | grep ZERO_TYPE)"
assert_contains "4.8.3 /dev/urandom 可读" "[URAND_N=16]" "$out"
assert_contains "4.8.3 /dev/urandom 为字符设备" "character special file" "$(echo "$out" | grep URAND_TYPE)"
assert_contains "4.8.4 /dev/random 可读" "[RAND_N=8]" "$out"
assert_contains "4.8.4 /dev/random 为字符设备" "character special file" "$(echo "$out" | grep RAND_TYPE)"

summary
teardown
exit_code
