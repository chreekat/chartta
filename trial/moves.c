/* Moves fingers on a touch screen of its own making, the same way each time,
   and prints after each move when it began and ended and when the frames of
   the layer named by the first argument reached the screen. Times are in ns of
   the monotonic clock. Runs as adb's shell. With "pinches" after the layer it only pinches. */
#include <errno.h>
#include <fcntl.h>
#include <linux/uinput.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

enum { RANGE = 10000, STEP_NS = 8000000 };

static int device;

static long long now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000000000LL + t.tv_nsec;
}

static void until(long long when) {
    struct timespec t = {when / 1000000000, when % 1000000000};
    while (clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &t, NULL) == EINTR) {}
}

static void emit(int type, int code, int value) {
    struct input_event event = {.type = type, .code = code, .value = value};
    if (write(device, &event, sizeof event) != sizeof event) {
        perror("uinput");
        exit(1);
    }
}

typedef struct {
    double x, y;
} Point;

/* Of the screen's width and height. */
static void place(int fingers, const Point *at, int first) {
    static int id;
    for (int i = 0; i < fingers; i++) {
        emit(EV_ABS, ABS_MT_SLOT, i);
        if (first) emit(EV_ABS, ABS_MT_TRACKING_ID, id++ & 0xffff);
        emit(EV_ABS, ABS_MT_POSITION_X, at[i].x * RANGE);
        emit(EV_ABS, ABS_MT_POSITION_Y, at[i].y * RANGE);
    }
    if (first) emit(EV_KEY, BTN_TOUCH, 1);
    emit(EV_SYN, SYN_REPORT, 0);
}

static void lift(int fingers) {
    for (int i = 0; i < fingers; i++) {
        emit(EV_ABS, ABS_MT_SLOT, i);
        emit(EV_ABS, ABS_MT_TRACKING_ID, -1);
    }
    emit(EV_KEY, BTN_TOUCH, 0);
    emit(EV_SYN, SYN_REPORT, 0);
}

static void clear(const char *layer) {
    char command[1024];
    fflush(stdout);
    snprintf(command, sizeof command, "dumpsys SurfaceFlinger --latency-clear '%s'", layer);
    if (system(command)) printf("dumpsys failed\n");
}

/* What Android said of the layer's frames during a move. It remembers about
   63 of them, a second's worth, so it is asked more often than that, and
   says most of them more than once. */
static char said[1 << 20];
static size_t length;
static atomic_int moving;

static void ask(const char *layer) {
    char command[1024];
    snprintf(command, sizeof command, "dumpsys SurfaceFlinger --latency '%s'", layer);
    FILE *answer = popen(command, "r");
    if (!answer) return;
    size_t got;
    while ((got = fread(said + length, 1, sizeof said - length, answer)) > 0) length += got;
    if (pclose(answer)) fprintf(stderr, "dumpsys failed\n");
}

static void *watch(void *layer) {
    for (long long next = now() + 400000000; moving; next += 400000000) {
        until(next);
        ask(layer);
    }
    return NULL;
}

/* Has the fingers go from one place to the other in so many ms, evenly, and
   then either rest before they lift, so that nothing is flung, or not. */
static void move(const char *layer, const char *name, int fingers, const Point *from, const Point *to, int ms, int rest) {
    clear(layer);
    length = 0;
    moving = 1;
    pthread_t watcher;
    if (pthread_create(&watcher, NULL, watch, (void *)layer)) exit(1);
    long long start = now() + 50000000, end = start + ms * 1000000LL;
    until(start);
    for (long long t = start; t <= end; t += STEP_NS) {
        double part = (double)(t - start) / (end - start);
        Point at[2];
        for (int i = 0; i < fingers; i++) {
            at[i].x = from[i].x + part * (to[i].x - from[i].x);
            at[i].y = from[i].y + part * (to[i].y - from[i].y);
        }
        until(t);
        place(fingers, at, t == start);
    }
    if (rest) until(end + 150000000);
    lift(fingers);
    until(start + 1900000000);
    moving = 0;
    pthread_join(watcher, NULL);
    ask(layer);
    printf("move %s %lld %lld\n", name, start, end);
    fwrite(said, 1, length, stdout);
    /* For what the move brought into sight to be drawn. */
    until(now() + 700000000);
    if (!strcmp(name, "pinch-in-closer")) {
        /* Did the map come closer, and is it the same place in both apps? */
        if (system("screencap -p /data/local/tmp/chartta-trial/closer.png")) printf("screencap failed\n");
        until(now() + 300000000);
    }
}

int main(int count, char **arguments) {
    if (count < 2) return 2;
    int pinches = count > 2 && !strcmp(arguments[2], "pinches");
    const char *layer = arguments[1];
    device = open("/dev/uinput", O_WRONLY);
    if (device < 0) {
        perror("/dev/uinput");
        return 1;
    }
    ioctl(device, UI_SET_EVBIT, EV_KEY);
    ioctl(device, UI_SET_KEYBIT, BTN_TOUCH);
    ioctl(device, UI_SET_EVBIT, EV_ABS);
    ioctl(device, UI_SET_PROPBIT, INPUT_PROP_DIRECT);
    struct {
        int code, maximum;
    } axes[] = {{ABS_MT_SLOT, 1}, {ABS_MT_TRACKING_ID, 0xffff}, {ABS_MT_POSITION_X, RANGE}, {ABS_MT_POSITION_Y, RANGE}};
    for (unsigned i = 0; i < sizeof axes / sizeof *axes; i++) {
        struct uinput_abs_setup axis = {.code = axes[i].code, .absinfo = {.maximum = axes[i].maximum}};
        if (ioctl(device, UI_ABS_SETUP, &axis)) {
            perror("UI_ABS_SETUP");
            return 1;
        }
    }
    struct uinput_setup setup = {.id = {.bustype = BUS_VIRTUAL, .vendor = 1, .product = 1}, .name = "chartta trial fingers"};
    if (ioctl(device, UI_DEV_SETUP, &setup) || ioctl(device, UI_DEV_CREATE)) {
        perror("UI_DEV_CREATE");
        return 1;
    }
    /* For Android to find it. */
    sleep(2);

    /* Above chartta's keys, and clear of the edges, whose swipes are Android's. */
    const Point low[] = {{0.5, 0.48}}, high[] = {{0.5, 0.14}};
    const Point near[] = {{0.4, 0.3}, {0.6, 0.3}}, wide[] = {{0.1, 0.3}, {0.9, 0.3}};
    for (int i = 0; pinches && i < 5; i++) {
        move(layer, "pinch-in-closer", 2, near, wide, 1500, 1);
        move(layer, "pinch-out-again", 2, wide, near, 1500, 1);
    }
    for (int deep = pinches ? 2 : 0; deep < 2; deep++) {
        const char *names[2][4] = {{"drag-up", "drag-down", "fling-up", "fling-down"},
                                   {"deep-drag-up", "deep-drag-down", "deep-fling-up", "deep-fling-down"}};
        move(layer, names[deep][0], 1, low, high, 1500, 1);
        move(layer, names[deep][1], 1, high, low, 1500, 1);
        move(layer, names[deep][2], 1, low, high, 120, 0);
        move(layer, names[deep][3], 1, high, low, 120, 0);
        if (!deep) move(layer, "pinch-in-closer", 2, near, wide, 1500, 1);
    }
    if (!pinches) move(layer, "pinch-out-again", 2, wide, near, 1500, 1);
    ioctl(device, UI_DEV_DESTROY);
    return 0;
}
