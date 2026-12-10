# Aztec 4.3 runtime

There is one runtime patch: **runtime.patch**. It transforms the unpacked
original sources directly into the current runtime. No tarball overlay,
upgrade patch, or numbered patch chain is used.

The installation sequence is:

    Fetch/import -> unpack -> patch -> build -> extract startups -> install

The single `src/fetch/cross_aztec43` fetcher performs this whole sequence.
Like the other fetchers, it is sourced only by `fetch_tools`, uses the
provided environment/helpers, and has no command-line interface.
The baseline is AztecC86.zip plus DOS11.ARC from az8634b.zip.
`unpack` extracts and normalizes source line endings.

The preserved build tree is `archive/aztec43`: sources in `src/`, original
tools (including the archive extractor and compiler backup) in `bin/`, build
headers in `include/`, rebuilt libraries in `lib/`, and patch/build markers
at its root. The final `share/aztec43` contains only `bin/`, `include/`,
and `lib/`. Builds use `AZTEC43_ROOT` to direct all Aztec 4.3 wrappers to
the archive tree, without modifying the active installation.

On the first run against a legacy installation, the entire tree is copied
into archive before any cleanup, preserving local source/header edits and
build state. If both source trees exist and differ, installation stops for
reconciliation. Products are copied into share after the build succeeds;
the preserved archive sources are not installed.

The final tool set excludes `arcv.com`, `c.exe`, `cc.exe.bak`, `crc.exe`,
`diff.exe`, `grep.exe`, `hd.com`, `ctags.com`, `ctoeng.com`, `engtoc.com`,
`ls.com`/`ls.exe`, `rm.c`, `rm.exe`, `z.exe`, and `term.exe`. The compiler
chain, linker, librarian, object utilities, debug/OMF converters, standalone
preprocessor, make, debuggers, and profiler are retained.
The patched compiler itself remains installed. After the runtime is
installed, the fetcher builds and installs the acc driver (native `acc` and
DOS `acc.exe`) into `share/aztec43/bin` with `make -C src/aztec43-acc install`.
The Aztec 5.2 overlay fetcher is unchanged.

`apply_patches` checks the whole patch before writing. Its single marker,
`archive/aztec43/patched-runtime`, contains the identity of runtime.patch.
A matching marker makes subsequent calls a no-op. A source tree already
containing the full patch (including the former v9 installation) is adopted
without applying anything again. Old numbered markers are removed. A new
patch identity clears `built` so the libraries are rebuilt. An incompatible
or partially patched tree is rejected without changing its sources.

## Install and rebuild

For installation, run `./fetch_tools` from the repository root.
To rebuild an existing compatible installation:

    rm -f archive/aztec43/built
    ./fetch_tools
    make -C src/aztecreg clean check dos-check

The fetcher skips compilation when the archive build tree is marked `built`;
removing that marker forces a rebuild. A failed build leaves it absent, so the next run
retries. Edit sources under `archive/aztec43/src` and headers under
`archive/aztec43/include`, then use the same rebuild command. Installation
copies the resulting headers/libraries into share. Do not maintain a second
editable source tree inside share.

For an old partial installation that is rejected, preserve the whole directory
before a fresh install (choose a backup name that does not already exist):

    mv archive/aztec43 archive/aztec43.backup
    ./fetch_tools

If an old source-bearing share tree also exists, preserve it outside
`share/aztec43` before retrying so it is not imported again.
Keep local source edits in the backups for review and reapplication.
The installer does not overwrite an incompatible source tree automatically.

## Regenerate the patch

Keep a pristine copy after fetching and unpacking the original distributions,
before applying any runtime patch. Generate the sole patch directly against it:

    src/aztec43-patch/build_patches "$pristine" "$edited" src/aztec43-patch/runtime.patch

Always use the original distribution as the baseline, never the previous
patched revision. The generator preserves vintage line endings. Verify the
result by applying it to a fresh copy, comparing sources, rebuilding, and
running the regression suite.

The wrappers in bin/ and fetchers in src/fetch are maintained directly in
this repository; they are not embedded in runtime.patch. The compiler's
batch-mode executable fix is also a separate fetcher step.

## Runtime behavior and regression coverage

The string comparisons fold ASCII A through Z. The bounded formatter uses the
Aztec format engine and its 16-bit int count. Link the math library before the
C library for floating-point formats or calculations. INFINITY and INFINITE
use an IEEE binary64 value; the software runtime also preserves infinity
and NaN during binary32 promotion. These extensions do not add IEEE exception handling.

Run `make -C src/aztecreg dos-check` for DOS 1.x and the four DOS 2.x memory models.
The CP/M status probe supplies version 3.1 or 3.2 at the BDOS entry point
and records whether shutdown calls function 108 with the value returned
by main. It works with an emulator that does not expose that value to
the host shell.

For BDOS versions above 3.1, exit passes the 16-bit status to function
108. The one exception is -1, which maps to the application failure code
0xff00 because 0xffff asks BDOS to read the previous status.


The integer conversions share one range-checked parser. The old misspelled
`stroul` declaration is a macro alias for `strtoul`. `strtod` accepts C89
decimal syntax and uses the existing Aztec `atof` arithmetic after limiting
the input to 18 significant digits and a bounded decimal exponent. Its
rounding precision follows that engine. Representable subnormal results are preserved, with ERANGE reporting
underflow; values below the rounding threshold become signed zero.

The printf and vprintf families share the original format engine. Registering
an exit callback pulls in the 32-slot atexit table. Programs using no callbacks
only pay for a null hook in their existing startup module.

DOS 1.1 reuses the DOS 2.x time, clock, localtime, gmtime, ctime and asctime
objects. Aztec time_t retains its packed DOS date/time representation, with
two-second resolution. clock() retains Aztec's hundredths-of-a-second
wall-clock convention, including midnight rollover. Existing callers retain those Aztec representations.

CP/M-86, Concurrent CP/M-86 and Concurrent DOS have `time`, `clock`,
`localtime`, `gmtime`, `ctime`, `asctime` and `mktime` too. `cpm86/time.asm`
reads the clock through the BDOS with the version rules of cpm86-hacking's
`util.lib` (BDOS 105 above version 22h, the system data area at 22h), and
returns the same packed DOS `time_t`; the calendar code is the DOS objects.
`clock` has one-second resolution. `make -C src/aztecreg cpmtime-check` runs
the conversion routines on DOS. The whole path was run as a CP/M-86 program
under emu2 (BDOS version 31h, `T_GET`) and on CP/M-86 1.1 under PCE (BDOS
version 22h, system data area); both pass.

All targets supply `mktime` and `difftime`.
They use the existing packed DOS `time_t`, not a Unix timestamp. `mktime`
normalizes month/day/hour/minute/second fields, ignores input weekday/year-day,
and returns `(time_t)-1` without changing the input on dates outside
1980-01-01 through 2107-12-31. Odd seconds round down to the representable
two-second boundary; the returned `struct tm` reflects that timestamp.
There is no timezone/DST database: `tm_isdst` and the Aztec `tm_hsec`
extension become zero, matching local civil time. `difftime` computes signed
seconds between valid packed timestamps, including differences exceeding
32-bit signed seconds. The shared Gregorian calendar also fixes `localtime`
weekday/year-day calculations after February 2100. `difftime` resides in the math libraries,
like `atof`/`strtod`: link the chosen math library before the DOS C library.
`mktime` needs only the C library. Their prototypes are in `time.h`.
`make -C src/aztecreg time-check` runs all five DOS libraries with software
and interrupt-based 8087 math, and link-checks inline 8087 math (emu2 has no
hardware 8087). It is also part of `dos-check`.

`strftime` is implemented in every library (C locale; `%Z` is empty).
setlocale, strcoll and strxfrm remain unimplemented and have no public
declarations. `abs` is now a library function. `regs.h` and `x86.h` declare
the machine-level verbs (`sysint`, `farcall`, `segread`, `peek`/`poke`,
ports, `movblock`, far-pointer helpers); `memory.h` declares `movmem`,
`setmem` and `swapmem`. See [the C library reference](../../docs/aztec43/clib-ref.md).

The runtime supplies isinf and isnan as double-based C99-name extensions.
They share a binary64 classifier independent of the math engine. Floating
expressions still follow the vintage compiler's promotion and arithmetic rules.

Software binary64 fmod uses integer significand division.
The integer algorithm handles subnormals and signed zero. The software
binary64 load/store and arithmetic paths now preserve subnormals, including
function arguments/returns. Underflow shifts the significand with sticky
guard bits instead of substituting the smallest normal value. Halfway
rounding uses ties-to-even, and deeply underflowing products retain their
sign when rounded to zero. `frexp` and `ldexp` share normalization helpers
with software division and multiplication; their mixed-8087 software branches
use the same code. Multiplication normalizes both significands and restores
a saved subnormal secondary afterward, using 12 temporary stack bytes.
This does not change binary32 subnormal handling or guarantee full IEEE
exception/flag semantics or correctly rounded decimal parsing.

`make -C src/aztecreg subnormal-check` runs 1,408 bit-pattern and API checks
per software configuration, across six targets and both `soft` and `auto`
math libraries (16,896 checks). It also link-checks six inline-8087 builds.
The table uses independently computed binary64 boundary results; it checks
both signs, the normal boundary, halfway rounding, non-power-of-two scaling,
stored/reloaded values,
`strtod`, formatting, `frexp`, `ldexp`, `fmod`, `sqrt` and `log`.
The hardware path requires separate execution validation: PCE was previously
shown to produce NaN in a raw 8087 subnormal multiplication without Aztec.
No emulator change is included here.

 Zero divisors and infinite
numerators produce a quiet NaN and EDOM; NaNs propagate. The existing 8087
implementation is unchanged. It also fixes realloc(NULL), preservation of the
original allocation on failure, free(NULL), allocation-size overflow, the full
unsigned-byte ctype range, and ungetc EOF/buffer handling. fgetpos, fsetpos,
rewind, labs, div and ldiv reuse existing runtime operations. Realloc shrinking
keeps the existing block, avoiding an unnecessary allocation and copy.

setvbuf remains deferred: the legacy output paths do not yet implement its
full line-buffering contract.

The build orders every rebuilt C and math archive with Aztec's ord utility
before invoking the librarian. This is required by the single-pass linker:
printf must precede its vfprintf provider, atoi/atol their strtol provider,
and file-position wrappers their underlying stdio providers. The combined
regression previously hid these dependencies by directly referencing both.
`make -C src/aztecreg link-check` now links each of 31 entry-point cases alone
across all six targets, including all three math backends for the math cases.
The normal `check` target includes these isolated links. ord reports the
legacy cycles. The archive recipe places croot first so its dependencies
are visible before scanning the ordered members; the linker wrapper supplies
the matching startup object explicitly before the archive. The isolated tests
also cover an empty main, DOS time/clock, and DOS 2 profiling entry points.

The linker wrappers inspect `-f` response files as well as direct arguments
when selecting startup objects. `make -C src/aztecreg response-check` links
and executes all six targets with the library specified only inside LF and
CRLF response files. Caller-provided AZTEC_STARTUP/AZTEC_NOSTARTUP overrides
still take precedence. This wrapper correction requires no runtime rebuild.

`inf-check` compiles its own regression sources and links only installed
libraries; it does not require the archive build tree. Assembly of the mixed
floating-point backend is covered by building the runtime libraries.

[Infinity support](INF.md) and [DOS file resizing](TRUNCATE.md) are included
in the single runtime patch. Tests link installed libraries directly:

    make -C src/aztecreg clean check dos-check expr-inf-check EXPR_SOURCE="$expr_dir"
    make -C src/aztecreg truncate-pce-check DOS11_SOURCE="$dos_fixture_dir"

The normal regression suite uses its own test sources and the installed
tools, headers, and libraries. It does not require the toolchain sources or
the archive directory.

The optional PCE test requires the separate DOS 1.1 image checkout.
CP/M close now propagates a failed BDOS 16 result as `-1` with `EIO`, so
`fclose` and editor saves can detect a failed directory update. `close-check`
injects that failure and checks both descriptor and stream close paths.
