#!/bin/sh
set -eu
acc=$1
emu=$2
root=$3
fixtures=$4
work=$(mktemp -d "${TMPDIR:-/tmp}/acc-dos-check.XXXXXX")
trap 'rm -rf "$work"' EXIT

printf 'int main(void) { return 0; }\n' > "$work/main.c"
printf 'int main( {\n' > "$work/bad.c"
for part in 1 2 3 4 5 6 7 8; do
    printf 'int part%s(void) { return %s; }\n' "$part" "$part" > "$work/part$part.c"
done
export EMU2_DRIVE_C=$work
export EMU2_DRIVE_D=$root
export EMU2_CWD='C:\'
export EMU2_DEFAULT_DRIVE=C
dos_acc() {
    "$emu" "$acc" -toolroot='D:\' "$@"
}
cd "$work"

"$emu" "$acc" -toolroot='D:\' -target=dos2 main.c -o hello.exe
test -s hello.exe
"$emu" "$work/hello.exe"
"$emu" "$acc" -toolroot='D:\' -target=dos2 main.c part1.c part2.c \
    part3.c part4.c part5.c part6.c part7.c part8.c -o many.exe
test -s many.exe
"$emu" "$work/many.exe"

dos_acc -target=dos2 -c main.c
printf 'main.o\r\n' > objects.inp
dos_acc -target=dos2 objects.inp -o fromlist.exe
test -s fromlist.exe
"$emu" "$work/fromlist.exe"

# A real E: path must survive both argv and linker response serialization.
mkdir ext tmpdir
cp main.c ext/main.c
(
    export EMU2_DRIVE_E=$work/ext
    dos_acc -target=dos2 -c 'E:\main.c' -o 'E:\main.o'
    test -s ext/main.o
    dos_acc -target=dos2 'E:\main.o' -o frome.exe
    test -s frome.exe
)

# The symbolic plan fits, but a longer workspace pushes the child over 126.
value=$(printf '%050d' 0)
dos_acc -### -c "-DX=$value" main.c >tail-plan.log 2>&1
status=0
"$emu" "$acc" -toolroot='D:\' -c "-DX=$value" main.c \
    -- 'CCTEMP=C:\tmpdir' >tail.log 2>&1 || status=$?
test "$status" -eq 1
grep -F 'translated DOS command line too long' tail.log >/dev/null
if grep -F 'Aztec C86 Pass1' tail.log; then exit 1; fi
test -z "$(ls -A tmpdir)"

cp hello.exe preserved.exe
status=0
"$emu" "$acc" -toolroot='D:\' -target=dos2 bad.c -o hello.exe \
    >failure.log 2>&1 || status=$?
if [ "$status" -eq 0 ]; then
    printf 'Expected the DOS compiler failure to propagate\n' >&2
    exit 1
fi
cmp hello.exe preserved.exe
grep -q 'backend failed' failure.log

mkdir overlays
cp "$fixtures/ovrmain.c" "$fixtures/ovrfunc1.c" "$fixtures/ovrfunc2.c" overlays/
(
    cd overlays
    export EMU2_CWD='C:\overlays'
    dos_acc -target=cpm86 -c ovrmain.c
    dos_acc -target=cpm86 -c ovrfunc1.c
    dos_acc -target=cpm86 -c ovrfunc2.c
    dos_acc -target=cpm86 -overlay-root=1020,a00 ovrmain.o -o ovraza.cmd
    test -s ovraza.cmd
    test -s ovraza.rsm
    dos_acc -target=cpm86 -overlay=ovraza.rsm ovrfunc1.o -o ovrfunc1.ovr
    dos_acc -target=cpm86 -overlay=ovraza.rsm ovrfunc2.o -o ovrfunc2.ovr
    test -s ovrfunc1.ovr
    test -s ovrfunc2.ovr
    output=$("$emu" "$work/overlays/ovraza.cmd")
    printf '%s\n' "$output" | tr -d '\r' |
        grep -qx 'Hello from c (ansi cc with overlay1): fn1(10,20)=80'
    printf '%s\n' "$output" | tr -d '\r' |
        grep -qx 'Hello from c (ansi cc with overlay2): fn2(10,20)=130'
)

# P5 on the DOS build: the DOS 2 overlay program, beside the CP/M-86 one.
(
    cd overlays
    export EMU2_CWD='C:\overlays'
    dos_acc -target=dos2 -c ovrmain.c -o ovrmaind.o
    dos_acc -target=dos2 -c ovrfunc1.c -o ovrfnd1.o
    dos_acc -target=dos2 -c ovrfunc2.c -o ovrfnd2.o
    dos_acc -overlay-root=1020,a00 ovrmaind.o -o ovrazd.exe
    test -s ovrazd.rsm
    dos_acc -target=dos2 -overlay=ovrazd.rsm ovrfnd1.o -o ovrfnd1.ovr
    dos_acc -target=dos2 -overlay=ovrazd.rsm ovrfnd2.o -o ovrfnd2.ovr
    output=$("$emu" "$work/overlays/ovrazd.exe")
    printf '%s\n' "$output" | tr -d '\r' |
        grep -qx 'Hello from c (ansi cc with overlay1): fn1(10,20)=80'
    printf '%s\n' "$output" | tr -d '\r' |
        grep -qx 'Hello from c (ansi cc with overlay2): fn2(10,20)=130'
)

# P4 on the DOS build: -g with .dbg publication, a linker memory hint.
"$emu" "$acc" -toolroot='D:\' -g -Wl,-S400 main.c -o debug.exe
test -s debug.exe
test -s debug.dbg
"$emu" "$work/debug.exe"

# Check the CMD DATA words written by ln, including MAX raised to MIN.
dos_acc -target=cpm86 -Wl,-S400 -Wl,-X1 main.c -o small.cmd
dos_acc -Wl,-S800 -Wl,-X200 main.c -o larger.cmd
"$emu" "$work/small.cmd"
data_limits() {
    od -An -tu1 -j14 -N4 "$1" | awk 'NF == 4 { print $1+256*$2, $3+256*$4 }'
}
set -- $(data_limits small.cmd) $(data_limits larger.cmd)
test "$1" -eq "$2"
test "$(( $3 - $1 ))" -eq 64
test "$4" -eq 512
cp small.cmd keep.cmd
status=0
dos_acc -Wl,-X1001 main.c -o keep.cmd >max.log 2>&1 || status=$?
test "$status" -eq 1
grep -F 'CMD DATA exceeds 64 KiB' max.log
cmp small.cmd keep.cmd
printf 'unsigned char reserve[52000];\nint main(void) { return 0; }\n' > big.c
status=0
dos_acc big.c -o keep.cmd >big.log 2>&1 || status=$?
test "$status" -eq 1
grep -F 'CMD DATA exceeds 64 KiB' big.log
cmp small.cmd keep.cmd

for path in A??????; do
    if [ -d "$path" ]; then
        printf 'DOS acc left a private workspace: %s\n' "$path" >&2
        exit 1
    fi
done
printf 'ACC DOS EXEC CHECK PASS\n'
