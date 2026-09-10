// Real per-band spectrum of what the default sink is playing.
//
// Captures the default sink's monitor through `pw-record`, runs a windowed
// FFT over the last `--fft` samples every 1/`--fps` seconds, folds the bins
// into `--bands` log-spaced bands, and prints one NDJSON frame per tick:
//
//   {"bands":[0.812,0.774,...]}        low frequency first, 0..1 each
//
// The scale is a fixed decibel window (`--floor` dB up to 0 dB, where 0 dB is
// a full-scale sine landing in one band), plus two things that are constant
// across a frame and therefore never change which band is tallest:
//
//   - a gentle display tilt (`--tilt` dB/octave above 200 Hz) so highs, which
//     carry far less energy in any real mix, are not permanently asleep;
//   - a slow lift-only automatic gain (`--agc-max` dB) so quiet listening
//     levels still fill the strip. It only ever raises the whole frame, never
//     one band, and it releases over seconds so a chorus still lands harder
//     than the verse before it.
//
// Silence is detected on the raw samples; one all-zero frame is printed and
// then nothing until signal returns, so an idle consumer stays idle.
//
// No dependencies beyond libm and pw-record. Built on demand by
// bin/omarchy-spectrum.
#define _POSIX_C_SOURCE 200809L
#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif
#include <errno.h>
#include <math.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static volatile sig_atomic_t stop_requested = 0;
static pid_t child_pid = -1;

static void on_signal(int sig) {
    (void) sig;
    stop_requested = 1;
}

static void usage(const char *argv0) {
    fprintf(stderr,
            "usage: %s [--bands N] [--fps F] [--rate R] [--fft N] [--fmin Hz] [--fmax Hz]\n"
            "          [--floor dB] [--tilt dB/oct] [--agc-max dB] [--target NAME] [--stdin]\n",
            argv0);
}

static double arg_double(int argc, char **argv, int *i, const char *argv0) {
    if (*i + 1 >= argc) {
        usage(argv0);
        exit(64);
    }
    return atof(argv[++*i]);
}

// In-place iterative radix-2 complex FFT. n must be a power of two.
static void fft(double *re, double *im, int n) {
    for (int i = 1, j = 0; i < n; i++) {
        int bit = n >> 1;
        for (; j & bit; bit >>= 1)
            j ^= bit;
        j ^= bit;
        if (i < j) {
            double t = re[i]; re[i] = re[j]; re[j] = t;
            t = im[i]; im[i] = im[j]; im[j] = t;
        }
    }
    for (int len = 2; len <= n; len <<= 1) {
        double ang = -2.0 * M_PI / len;
        double wr = cos(ang), wi = sin(ang);
        for (int i = 0; i < n; i += len) {
            double cr = 1.0, ci = 0.0;
            for (int k = 0; k < len / 2; k++) {
                int a = i + k, b = i + k + len / 2;
                double xr = re[b] * cr - im[b] * ci;
                double xi = re[b] * ci + im[b] * cr;
                re[b] = re[a] - xr; im[b] = im[a] - xi;
                re[a] += xr; im[a] += xi;
                double ncr = cr * wr - ci * wi;
                ci = cr * wi + ci * wr;
                cr = ncr;
            }
        }
    }
}

static ssize_t read_full(int fd, void *buf, size_t len) {
    size_t got = 0;
    while (got < len) {
        ssize_t r = read(fd, (char *) buf + got, len - got);
        if (r == 0)
            return (ssize_t) got;
        if (r < 0) {
            if (errno == EINTR) {
                if (stop_requested)
                    return -1;
                continue;
            }
            return -1;
        }
        got += (size_t) r;
    }
    return (ssize_t) got;
}

int main(int argc, char **argv) {
    int bands = 26, fps = 30, rate = 48000, fft_n = 4096;
    double fmin = 40.0, fmax = 16000.0, floor_db = -60.0, tilt = 1.5, agc_max = 18.0;
    const char *target = NULL;
    int from_stdin = 0; // --stdin: raw f32 mono on stdin instead of pw-record (tests)

    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--bands")) bands = (int) arg_double(argc, argv, &i, argv[0]);
        else if (!strcmp(argv[i], "--fps")) fps = (int) arg_double(argc, argv, &i, argv[0]);
        else if (!strcmp(argv[i], "--rate")) rate = (int) arg_double(argc, argv, &i, argv[0]);
        else if (!strcmp(argv[i], "--fft")) fft_n = (int) arg_double(argc, argv, &i, argv[0]);
        else if (!strcmp(argv[i], "--fmin")) fmin = arg_double(argc, argv, &i, argv[0]);
        else if (!strcmp(argv[i], "--fmax")) fmax = arg_double(argc, argv, &i, argv[0]);
        else if (!strcmp(argv[i], "--floor")) floor_db = arg_double(argc, argv, &i, argv[0]);
        else if (!strcmp(argv[i], "--tilt")) tilt = arg_double(argc, argv, &i, argv[0]);
        else if (!strcmp(argv[i], "--agc-max")) agc_max = arg_double(argc, argv, &i, argv[0]);
        else if (!strcmp(argv[i], "--stdin")) from_stdin = 1;
        else if (!strcmp(argv[i], "--target")) {
            if (i + 1 >= argc) { usage(argv[0]); return 64; }
            target = argv[++i];
        } else {
            usage(argv[0]);
            return 64;
        }
    }
    if (bands < 1 || bands > 512 || fps < 1 || fps > 120 || rate < 8000 || rate > 192000
        || fft_n < 256 || fft_n > 65536 || (fft_n & (fft_n - 1)) || floor_db >= 0) {
        usage(argv[0]);
        return 64;
    }
    if (fmax > rate / 2.0) fmax = rate / 2.0;
    if (fmin < 1.0) fmin = 1.0;
    if (fmin >= fmax) { usage(argv[0]); return 64; }

    signal(SIGTERM, on_signal);
    signal(SIGINT, on_signal);
    signal(SIGHUP, on_signal);
    signal(SIGPIPE, SIG_IGN);

    // ---- capture: pw-record on the default sink's monitor, raw f32 mono
    int pipefd[2] = { STDIN_FILENO, -1 };
    if (!from_stdin && pipe(pipefd) < 0) { perror("pipe"); return 71; }
    char latency[32];
    snprintf(latency, sizeof latency, "%dms", 1000 / fps);
    char rate_s[16];
    snprintf(rate_s, sizeof rate_s, "%d", rate);
    child_pid = from_stdin ? -1 : fork();
    if (!from_stdin && child_pid < 0) { perror("fork"); return 71; }
    if (child_pid == 0) {
        dup2(pipefd[1], STDOUT_FILENO);
        close(pipefd[0]);
        close(pipefd[1]);
        const char *args[24];
        int a = 0;
        args[a++] = "pw-record";
        args[a++] = "--raw";
        args[a++] = "--format"; args[a++] = "f32";
        args[a++] = "--rate"; args[a++] = rate_s;
        args[a++] = "--channels"; args[a++] = "1";
        args[a++] = "--latency"; args[a++] = latency;
        args[a++] = "-P"; args[a++] = "{ stream.capture.sink = true, node.name = omarchy-spectrum, media.role = Music }";
        if (target) { args[a++] = "--target"; args[a++] = target; }
        args[a++] = "-";
        args[a] = NULL;
        execvp("pw-record", (char *const *) args);
        perror("exec pw-record");
        _exit(127);
    }
    if (!from_stdin)
        close(pipefd[1]);

    // ---- analysis tables
    int hop = rate / fps;
    if (hop < 1) hop = 1;
    float *chunk = malloc(sizeof(float) * (size_t) hop);
    double *ring = calloc((size_t) fft_n, sizeof(double));
    double *window = malloc(sizeof(double) * (size_t) fft_n);
    double *re = malloc(sizeof(double) * (size_t) fft_n);
    double *im = malloc(sizeof(double) * (size_t) fft_n);
    double *edges = malloc(sizeof(double) * (size_t) (bands + 1));
    double *tilt_gain = malloc(sizeof(double) * (size_t) bands);
    double *out = malloc(sizeof(double) * (size_t) bands);
    char *line = malloc((size_t) bands * 8 + 32);
    if (!chunk || !ring || !window || !re || !im || !edges || !tilt_gain || !out || !line) {
        perror("malloc");
        return 71;
    }
    for (int i = 0; i < fft_n; i++)
        window[i] = 0.5 - 0.5 * cos(2.0 * M_PI * i / (fft_n - 1));
    // Log-spaced band edges in fractional bin units.
    double bin_hz = (double) rate / fft_n;
    for (int k = 0; k <= bands; k++)
        edges[k] = fmin * pow(fmax / fmin, (double) k / bands) / bin_hz;
    // Display tilt: a fixed per-band offset above 200 Hz, so it never changes
    // the relative motion of a band, only where it rests.
    for (int k = 0; k < bands; k++) {
        double centre_hz = sqrt(edges[k] * edges[k + 1]) * bin_hz;
        double oct = log2(centre_hz / 200.0);
        tilt_gain[k] = oct > 0 ? pow(10.0, tilt * oct / 20.0) : 1.0;
        tilt_gain[k] *= tilt_gain[k]; // power domain
    }
    // A full-scale sine under a Hann window sums to ~(N/4)^2 * 1.5 of power
    // across its main lobe; that is 0 dB.
    double ref = (fft_n / 4.0) * (fft_n / 4.0) * 1.5;
    double agc_db = 0.0;
    double agc_release_per_frame = 2.0 / fps; // dB per second, spread over ticks
    int ring_pos = 0;
    int silent_published = 0;

    while (!stop_requested) {
        ssize_t got = read_full(pipefd[0], chunk, sizeof(float) * (size_t) hop);
        if (got <= 0)
            break;
        int n_in = (int) (got / (ssize_t) sizeof(float));
        double peak = 0.0;
        for (int i = 0; i < n_in; i++) {
            double v = chunk[i];
            if (!(v == v)) v = 0.0; // NaN guard
            ring[ring_pos] = v;
            ring_pos = (ring_pos + 1) % fft_n;
            double av = fabs(v);
            if (av > peak) peak = av;
        }
        if (n_in < hop)
            break;

        // Silence on the raw signal: publish zeros once, then stay quiet.
        int silent = 1;
        for (int i = 0; i < fft_n; i++) {
            if (fabs(ring[i]) > 1e-5) { silent = 0; break; }
        }
        if (silent) {
            if (!silent_published) {
                silent_published = 1;
                fputs("{\"bands\":[", stdout);
                for (int k = 0; k < bands; k++)
                    fputs(k ? ",0" : "0", stdout);
                fputs("]}\n", stdout);
                if (fflush(stdout) != 0)
                    break;
            }
            continue;
        }
        silent_published = 0;

        for (int i = 0; i < fft_n; i++) {
            re[i] = ring[(ring_pos + i) % fft_n] * window[i];
            im[i] = 0.0;
        }
        fft(re, im, fft_n);

        // Fold bins into bands. Power is summed with fractional coverage at
        // the edges, so sub-bin bands at the bottom still get their share and
        // pink noise (equal energy per octave) reads flat.
        double frame_max_db = -1e9;
        for (int k = 0; k < bands; k++) {
            double lo = edges[k], hi = edges[k + 1];
            if (hi - lo < 1.0) { // widen very narrow bands to one bin of coverage
                double c = 0.5 * (lo + hi);
                lo = c - 0.5; hi = c + 0.5;
                if (lo < 0.5) { lo = 0.5; hi = 1.5; }
            }
            double sum = 0.0;
            int b0 = (int) floor(lo), b1 = (int) ceil(hi);
            if (b1 > fft_n / 2) b1 = fft_n / 2;
            for (int b = b0; b < b1; b++) {
                double cover_lo = lo > b ? lo : b;
                double cover_hi = hi < b + 1 ? hi : b + 1;
                double cover = cover_hi - cover_lo;
                if (cover <= 0 || b < 1) continue;
                sum += (re[b] * re[b] + im[b] * im[b]) * cover;
            }
            double db = 10.0 * log10(sum * tilt_gain[k] / ref + 1e-12);
            out[k] = db;
            if (db > frame_max_db) frame_max_db = db;
        }

        // Lift-only AGC: raise the frame so its loudest band reaches -6 dB,
        // fast to grab, slow to let go, never beyond agc_max and never below 0.
        double want = -6.0 - frame_max_db;
        if (want < 0) want = 0;
        if (want > agc_max) want = agc_max;
        if (want < agc_db) {
            agc_db = want; // louder: drop gain at once so nothing clips
        } else {
            agc_db += agc_release_per_frame;
            if (agc_db > want) agc_db = want;
        }

        char *p = line;
        p += sprintf(p, "{\"bands\":[");
        for (int k = 0; k < bands; k++) {
            double v = (out[k] + agc_db - floor_db) / (0.0 - floor_db);
            if (v < 0) v = 0;
            if (v > 1) v = 1;
            p += sprintf(p, k ? ",%.3f" : "%.3f", v);
        }
        p += sprintf(p, "]}\n");
        if (fputs(line, stdout) == EOF || fflush(stdout) != 0)
            break;
    }

    if (child_pid > 0) {
        kill(child_pid, SIGTERM);
        int status;
        waitpid(child_pid, &status, 0);
        if (!stop_requested && WIFEXITED(status) && WEXITSTATUS(status) == 127)
            return 127;
    }
    return stop_requested ? 0 : 1;
}
