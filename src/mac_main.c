/* MX Bike for classic 68k Macintosh: the machine layer (plat.h), the
 * screen, keyboard and mouse, engine sound and the main loop. Everything
 * else is the same portable C as the Amiga version.
 *
 * Needs a 68040 with an FPU, Color QuickDraw and System 7. The game draws
 * 320x256 in 256 colours into a buffer in RAM; this file copies it straight
 * to the screen: doubled to 640x512 on screens that big, or 640x480 (each
 * line twice, every eighth once) on a 13" monitor, which keeps the shape
 * the picture had on a PAL Amiga. */
#include <Quickdraw.h>
#include <Windows.h>
#include <Menus.h>
#include <Fonts.h>
#include <Dialogs.h>
#include <TextEdit.h>
#include <Events.h>
#include <Files.h>
#include <Gestalt.h>
#include <LowMem.h>
#include <Memory.h>
#include <OSUtils.h>
#include <Sound.h>
#include <Timer.h>
#include <ToolUtils.h>
#include <Processes.h>
#include <AppleEvents.h>
#include <stdio.h>
#include <string.h>

#include "app.h"
#include "plat.h"
#include "engine_data.h"
#include "font8x8_basic.h"

static unsigned char chunky[SCR_W * SCR_H];
static UiInput input;

/* -------------------------------------------------------------- utils */

static void message(const char *text)
{
    Str255 s;
    size_t n = strlen(text);
    if (n > 255)
        n = 255;
    s[0] = (unsigned char)n;
    memcpy(s + 1, text, n);
    ParamText(s, "\p", "\p", "\p");
    InitCursor();
    StopAlert(128, NULL);
}

/* The Microseconds trap (System 7): the count comes back in A0 (high) and
 * D0 (low). Multiversal has no declaration for it. */
static double now_seconds(void)
{
    register unsigned long hi __asm__("a0");
    register unsigned long lo __asm__("d0");
    __asm__ volatile(".short 0xA193" : "=r"(hi), "=r"(lo) : : "d1", "d2", "a1", "cc", "memory");
    return ((double)hi * 4294967296.0 + (double)lo) / 1000000.0;
}

/* ------------------------------------------------------------- files
 *
 * The game builds paths like "data/tracks/x.json" from plat_base(), which
 * is empty here. They become partial HFS paths (":data:tracks:x.json")
 * relative to the folder MX Bike is in. */

static short app_vref;
static long app_dir;

const char *plat_base(void) { return ""; }

static void mac_path(const char *path, Str255 out)
{
    int n = 0;
    if (path[0] != ':')
        out[++n] = ':';
    for (; *path && n < 255; path++)
        out[++n] = *path == '/' ? ':' : *path;
    /* "data/tracks/" ends in ':', which HFS takes as the folder itself */
    out[0] = (unsigned char)n;
}

long plat_read_file(const char *path, char *buf, long max)
{
    Str255 p;
    short ref;
    long n = max - 1;
    OSErr err;
    mac_path(path, p);
    if (HOpenDF(app_vref, app_dir, p, fsRdPerm, &ref) != noErr)
        return -1;
    err = FSRead(ref, &n, buf);
    FSClose(ref);
    if (err != noErr && err != eofErr)
        return -1;
    buf[n] = 0;
    return n;
}

int plat_write_file(const char *path, const char *buf, long len)
{
    Str255 p;
    short ref;
    long n = len;
    OSErr err;
    const char *leaf = strrchr(path, '/');
    leaf = leaf ? leaf + 1 : path;
    if (strlen(leaf) > 31) /* HFS names are at most 31 characters */
        return -1;
    mac_path(path, p);
    err = HCreate(app_vref, app_dir, p, 'MXBk', 'TEXT');
    if (err != noErr && err != dupFNErr)
        return -1;
    if (HOpenDF(app_vref, app_dir, p, fsWrPerm, &ref) != noErr)
        return -1;
    err = SetEOF(ref, 0);
    if (err == noErr)
        err = FSWrite(ref, &n, buf);
    FSClose(ref);
    FlushVol(NULL, app_vref);
    return err == noErr && n == len ? 0 : -1;
}

int plat_delete_file(const char *path)
{
    Str255 p;
    mac_path(path, p);
    return HDelete(app_vref, app_dir, p) == noErr ? 0 : -1;
}

void plat_mkdir(const char *path)
{
    Str255 p;
    HParamBlockRec pb;
    mac_path(path, p);
    if (p[0] > 1 && p[p[0]] == ':')
        p[0]--;
    memset(&pb, 0, sizeof(pb));
    pb.fileParam.ioNamePtr = p;
    pb.fileParam.ioVRefNum = app_vref;
    pb.fileParam.ioDirID = app_dir;
    PBDirCreateSync(&pb);
}

int plat_list_dir(const char *dir, char (*names)[64], int max)
{
    Str255 p;
    CInfoPBRec pb;
    Str63 name;
    long dir_id;
    int i, n = 0;

    /* find the folder's id */
    mac_path(dir, p);
    if (p[0] > 1 && p[p[0]] == ':')
        p[0]--;
    memset(&pb, 0, sizeof(pb));
    pb.dirInfo.ioNamePtr = p;
    pb.dirInfo.ioVRefNum = app_vref;
    pb.dirInfo.ioDrDirID = app_dir;
    pb.dirInfo.ioFDirIndex = 0;
    if (PBGetCatInfoSync(&pb) != noErr || !(pb.dirInfo.ioFlAttrib & ioDirMask))
        return 0;
    dir_id = pb.dirInfo.ioDrDirID;

    for (i = 1; n < max; i++) {
        memset(&pb, 0, sizeof(pb));
        pb.hFileInfo.ioNamePtr = name;
        pb.hFileInfo.ioVRefNum = app_vref;
        pb.hFileInfo.ioDirID = dir_id;
        pb.hFileInfo.ioFDirIndex = (short)i;
        if (PBGetCatInfoSync(&pb) != noErr)
            break;
        if (pb.hFileInfo.ioFlAttrib & ioDirMask)
            continue;
        if (name[0] == 0 || name[1] == '.')
            continue;
        memcpy(names[n], name + 1, name[0]);
        names[n][name[0]] = 0;
        n++;
    }
    return n;
}

void plat_today(char *out)
{
    unsigned long secs;
    DateTimeRec d;
    GetDateTime(&secs);
    SecondsToDate(secs, &d);
    sprintf(out, "%04d-%02d-%02d", d.year, d.month, d.day);
}

/* -------------------------------------------------------------- font */

static unsigned char font_data[8 * 97];
static unsigned long font_loc[97];
static PlatFont font = {font_data, font_loc, 32, 127, 97, 8, 8};

const PlatFont *plat_font(void)
{
    static int made;
    int c, r, b;
    if (!made) {
        for (c = 32; c <= 128; c++) {
            font_loc[c - 32] = ((unsigned long)(c - 32) * 8 << 16) | 8;
            for (r = 0; r < 8; r++) {
                unsigned char bits = c < 128 ? (unsigned char)font8x8_basic[c][r] : 0x7e, out = 0;
                for (b = 0; b < 8; b++)
                    if (bits & (1 << b))
                        out |= 0x80 >> b;
                font_data[r * 97 + (c - 32)] = out;
            }
        }
        made = 1;
    }
    return &font;
}

/* ------------------------------------------------------------- sound
 *
 * The Amiga plays the engine loops on Paula and sets the pitch with the
 * period register. Here one Sound Manager double buffer channel plays our
 * own mix: the on- and off-throttle loops, resampled to the pitch, mixed at
 * their volumes. The mixer runs at interrupt time and only reads the few
 * values the main loop sets. */

#define OUT_RATE 22254.54545
#define SND_FRAMES 1024
#define PAULA_CLOCK 3546895.0

static SndChannelPtr snd_chan;
static SndDoubleBufferHeader snd_header;
static SndDoubleBufferPtr snd_buf[2];
static int audio_ok;

/* set by the main loop, read by the mixer */
static volatile unsigned long mix_step;  /* source samples per output sample, 16.16 */
static volatile int mix_vol_on, mix_vol_off; /* 0..64 */
static volatile int mix_loop = -1;       /* loop to play */
static volatile int mix_stop;
/* the mixer's own */
static int play_loop = -1;
static unsigned long play_pos;           /* 16.16 */

static pascal void snd_doubleback(SndChannelPtr chan, SndDoubleBufferPtr db)
{
    unsigned char *out = (unsigned char *)db->dbSoundData;
    int i;
    (void)chan;
    if (play_loop < 0)
        play_loop = mix_loop;
    if (play_loop < 0 || mix_stop) {
        memset(out, 0x80, SND_FRAMES);
    } else {
        unsigned long step = mix_step, len = engine_len[play_loop] << 16, pos = play_pos;
        int von = mix_vol_on, voff = mix_vol_off;
        const signed char *on = engine_data + engine_on[play_loop];
        const signed char *off = engine_data + engine_off[play_loop];
        for (i = 0; i < SND_FRAMES; i++) {
            unsigned long k = pos >> 16;
            int s = (on[k] * von + off[k] * voff) >> 6;
            if (s > 127)
                s = 127;
            else if (s < -128)
                s = -128;
            out[i] = (unsigned char)(s + 128);
            pos += step;
            if (pos >= len) {
                pos -= len;
                /* a new loop starts where the current one ends */
                if (mix_loop != play_loop && mix_loop >= 0) {
                    play_loop = mix_loop;
                    len = engine_len[play_loop] << 16;
                    if (pos >= len)
                        pos = 0;
                    on = engine_data + engine_on[play_loop];
                    off = engine_data + engine_off[play_loop];
                }
            }
        }
        play_pos = pos;
    }
    db->dbNumFrames = SND_FRAMES;
    db->dbFlags |= dbBufferReady;
}

static void audio_open(void)
{
    int i;
    /* SndPlayDoubleBuffer is in every Sound Manager since System 6.0.7 */
    if (SndNewChannel(&snd_chan, sampledSynth, 0x0080 /* initMono */, NULL) != noErr) {
        snd_chan = NULL;
        return;
    }
    for (i = 0; i < 2; i++) {
        snd_buf[i] = (SndDoubleBufferPtr)NewPtrClear(sizeof(SndDoubleBuffer) + SND_FRAMES);
        if (!snd_buf[i])
            return;
        snd_buf[i]->dbNumFrames = 0;
        snd_buf[i]->dbFlags = 0;
    }
    snd_header.dbhNumChannels = 1;
    snd_header.dbhSampleSize = 8;
    snd_header.dbhCompressionID = 0;
    snd_header.dbhPacketSize = 0;
    snd_header.dbhSampleRate = 0x56EE8BA3; /* 22254.54 Hz */
    snd_header.dbhBufferPtr[0] = snd_buf[0];
    snd_header.dbhBufferPtr[1] = snd_buf[1];
    snd_header.dbhDoubleBack = NewSndDoubleBackUPP(snd_doubleback);
    mix_stop = 1;
    snd_doubleback(snd_chan, snd_buf[0]);
    snd_doubleback(snd_chan, snd_buf[1]);
    if (SndPlayDoubleBuffer(snd_chan, &snd_header) != noErr)
        return;
    audio_ok = 1;
}

static void audio_close(void)
{
    int i;
    if (snd_chan) {
        SndDisposeChannel(snd_chan, true);
        snd_chan = NULL;
    }
    for (i = 0; i < 2; i++)
        if (snd_buf[i])
            DisposePtr((Ptr)snd_buf[i]);
}

/* Port of the Amiga's engine_sound(): picks the loop nearest the rpm, its
 * pitch and the on/off-throttle cross-fade. */
static float snd_load;

static void engine_sound(float rpm, float load, int on, float dt)
{
    float norm, vrpm, master, s, c, per, master_vol;
    int k;
    if (!audio_ok)
        return;
    snd_load += (m_clampf(load, 0.0f, 1.0f) - snd_load) * m_minf(dt * 14.0f, 1.0f);
    if (!on) {
        mix_stop = 1;
        return;
    }
    norm = (rpm - IDLE_RPM) / (REDLINE_RPM - IDLE_RPM);
    vrpm = engine_idle + norm * (engine_redline - engine_idle);
    k = 0;
    while (k + 1 < engine_loops && engine_rpm[k + 1] < vrpm)
        k++;
    if (k + 1 < engine_loops && vrpm * vrpm > engine_rpm[k] * engine_rpm[k + 1])
        k++;
    per = engine_period[k] * engine_rpm[k] / m_maxf(vrpm, 100.0f);
    per = m_clampf(per, 124.0f, 1000.0f);
    master = 0.3f + 0.12f * snd_load;
    m_sincos(snd_load * 0.5f * M_PIF, &s, &c);
    master_vol = 64.0f * master / 0.42f;
    mix_step = (unsigned long)(PAULA_CLOCK / per / OUT_RATE * 65536.0);
    mix_vol_on = (int)(s * master_vol + 0.5f);
    mix_vol_off = (int)(c * master_vol + 0.5f);
    mix_loop = k;
    mix_stop = 0;
}

/* ------------------------------------------------------------ display */

static GDHandle gd;
static WindowPtr window;
static short old_depth = 0, old_mbar = -1;
static RgnHandle mbar_rgn;
static int scale_mode; /* 0: 1x, 1: 640x480, 2: 640x512 */
static int out_w, out_h, out_x, out_y;
static unsigned char *screen_base;
static long screen_row;
static unsigned long cur_pal[256];
static int pal_n;

void plat_set_palette(const unsigned long *rgb, int n)
{
    ColorSpec spec[256];
    int i;
    if (n > 254)
        n = 254;
    for (i = 0; i < n; i++)
        cur_pal[i] = rgb[i];
    pal_n = n;
    /* index 0 is white and 255 black on the Mac; the game's colours go in
     * 1..n, and the copy to the screen adds 1 */
    for (i = 0; i < n; i++) {
        unsigned long c = rgb[i];
        spec[i].value = (short)(i + 1);
        spec[i].rgb.red = (unsigned short)(((c >> 16) & 0xff) * 0x101);
        spec[i].rgb.green = (unsigned short)(((c >> 8) & 0xff) * 0x101);
        spec[i].rgb.blue = (unsigned short)((c & 0xff) * 0x101);
    }
    if (gd && n > 0) {
        GDHandle old = GetGDevice();
        SetGDevice(gd);
        SetEntries(-1, (short)(n - 1), spec);
        SetGDevice(old);
    }
}

static void hide_menu_bar(void)
{
    Rect r;
    RgnHandle gray = GetGrayRgn();
    old_mbar = LMGetMBarHeight();
    r = (**gd).gdRect;
    r.bottom = r.top + old_mbar;
    mbar_rgn = NewRgn();
    RectRgn(mbar_rgn, &r);
    UnionRgn(gray, mbar_rgn, gray);
    LMSetMBarHeight(0);
}

static void show_menu_bar(void)
{
    if (old_mbar < 0)
        return;
    LMSetMBarHeight(old_mbar);
    DiffRgn(GetGrayRgn(), mbar_rgn, GetGrayRgn());
    DisposeRgn(mbar_rgn);
    old_mbar = -1;
    DrawMenuBar();
}

static int open_display(void)
{
    Rect r;
    PixMapHandle pm;
    int w, h;

    gd = GetMainDevice();
    pm = (**gd).gdPMap;
    if ((**pm).pixelSize != 8) {
        if (!HasDepth(gd, 8, 0, 0))
            return 0;
        old_depth = (**pm).pixelSize;
        if (SetDepth(gd, 8, 0, 0) != noErr)
            return 0;
        pm = (**gd).gdPMap;
    }
    if ((**gd).gdType != 0 /* clutType */)
        return 0;

    r = (**gd).gdRect;
    w = r.right - r.left;
    h = r.bottom - r.top;
    if (w >= 640 && h >= 512) {
        scale_mode = 2;
        out_w = 640;
        out_h = 512;
    } else if (w >= 640 && h >= 480) {
        scale_mode = 1;
        out_w = 640;
        out_h = 480;
    } else {
        scale_mode = 0;
        out_w = SCR_W;
        out_h = SCR_H;
        if (h < SCR_H)
            return 0;
    }
    out_x = (w - out_w) / 2;
    out_y = (h - out_h) / 2;

    hide_menu_bar();
    window = NewCWindow(NULL, &r, "\pMX Bike", true, plainDBox, (WindowPtr)-1, false, 0);
    if (!window)
        return 0;
    SetPort(window);
    PaintRect(&window->portRect); /* index 255: black */
    HideCursor();

    screen_base = (unsigned char *)(**pm).baseAddr;
    screen_row = (**pm).rowBytes & 0x3fff;
    return 1;
}

static void close_display(void)
{
    if (window) {
        ShowCursor();
        DisposeWindow(window);
        window = NULL;
    }
    show_menu_bar();
    if (gd) {
        RestoreDeviceClut(gd);
        if (old_depth)
            SetDepth(gd, old_depth, 0, 0);
    }
    DrawMenuBar();
    PaintBehind(NULL, GetGrayRgn());
}

/* one game line to the screen, doubled across */
static void put_line2(unsigned long *dst, const unsigned char *src)
{
    int x;
    for (x = 0; x < SCR_W; x += 2) {
        unsigned long a = src[x] + 1, b = src[x + 1] + 1;
        *dst++ = (a << 24) | (a << 16) | (b << 8) | b;
    }
}

static unsigned long line_buf[640 / 4];

static void present(void)
{
    signed char mode = 1; /* true32b */
    int y, sy;
    unsigned char *base = screen_base + out_y * screen_row + out_x;
    SwapMMUMode(&mode);
    if (scale_mode == 0) {
        for (y = 0; y < SCR_H; y++) {
            unsigned char *d = base + y * screen_row;
            const unsigned char *s = chunky + y * SCR_W;
            int x;
            for (x = 0; x < SCR_W; x++)
                d[x] = s[x] + 1;
        }
    } else {
        int y_out = 0;
        for (sy = 0; sy < SCR_H; sy++) {
            int reps = scale_mode == 2 ? 2 : ((sy & 7) == 7 ? 1 : 2);
            put_line2(line_buf, chunky + sy * SCR_W);
            for (y = 0; y < reps; y++, y_out++) {
                unsigned long *d = (unsigned long *)(base + y_out * screen_row);
                const unsigned long *s = line_buf;
                int x;
                for (x = 0; x < 640 / 16; x++) {
                    d[0] = s[0];
                    d[1] = s[1];
                    d[2] = s[2];
                    d[3] = s[3];
                    d += 4;
                    s += 4;
                }
            }
        }
    }
    SwapMMUMode(&mode);
}

/* ------------------------------------------------------------ input
 *
 * The game uses Amiga raw key codes; this table turns Mac virtual key
 * codes into them (0xff: no Amiga key). */

static const unsigned char mac_to_amiga[128] = {
    /* 00 */ 0x20, 0x21, 0x22, 0x23, 0x25, 0x24, 0x31, 0x32,
    /* 08 */ 0x33, 0x34, 0x30, 0x35, 0x10, 0x11, 0x12, 0x13,
    /* 10 */ 0x15, 0x14, 0x01, 0x02, 0x03, 0x04, 0x06, 0x05,
    /* 18 */ 0x0C, 0x09, 0x07, 0x0B, 0x08, 0x0A, 0x1B, 0x18,
    /* 20 */ 0x16, 0x1A, 0x17, 0x19, 0x44, 0x28, 0x26, 0x2A,
    /* 28 */ 0x27, 0x29, 0x0D, 0x38, 0x3A, 0x36, 0x37, 0x39,
    /* 30 */ 0x42, 0x40, 0x00, 0x41, 0xff, 0x45, 0xff, 0x66,
    /* 38 */ 0x60, 0x62, 0x64, 0x63, 0x61, 0x65, 0xff, 0xff,
    /* 40 */ 0xff, 0x3C, 0xff, 0x5D, 0xff, 0x5E, 0xff, 0xff,
    /* 48 */ 0xff, 0xff, 0xff, 0x5C, 0x43, 0xff, 0x4A, 0xff,
    /* 50 */ 0xff, 0xff, 0x0F, 0x1D, 0x1E, 0x1F, 0x2D, 0x2E,
    /* 58 */ 0x2F, 0x3D, 0xff, 0x3E, 0x3F, 0xff, 0xff, 0xff,
    /* 60 */ 0x54, 0x55, 0x56, 0x52, 0x57, 0x58, 0xff, 0xff,
    /* 68 */ 0xff, 0xff, 0xff, 0xff, 0xff, 0x59, 0xff, 0xff,
    /* 70 */ 0xff, 0xff, 0x5F, 0xff, 0xff, 0x46, 0x53, 0xff,
    /* 78 */ 0x51, 0xff, 0x50, 0x4F, 0x4E, 0x4D, 0x4C, 0xff,
};

static int quit_asked;

static void poll_input(int *show_debug)
{
    EventRecord ev;
    unsigned char kb[16];
    unsigned char held[128];
    Point p;
    int i;

    memset(input.pressed, 0, sizeof(input.pressed));
    input.lmb_pressed = input.lmb_released = input.rmb_pressed = 0;
    input.ntyped = 0;

    while (WaitNextEvent(everyEvent, &ev, 0, NULL)) {
        switch (ev.what) {
        case keyDown:
        case autoKey: {
            int code = (int)((ev.message & keyCodeMask) >> 8) & 0x7f;
            int ch = (int)(ev.message & charCodeMask);
            int ak = mac_to_amiga[code];
            if ((ev.modifiers & cmdKey) && (ch == 'q' || ch == 'Q')) {
                quit_asked = 1;
                break;
            }
            if (ev.what == keyDown && ak != 0xff) {
                input.pressed[ak] = 1;
                if (ak == K_F1)
                    *show_debug = !*show_debug;
            }
            if (code == 0x33)
                ch = 8;
            if (input.ntyped < 16 && !(ev.modifiers & cmdKey) &&
                ((ch >= 32 && ch < 127) || ch == 8 || ch == 13 || ch == 27))
                input.typed[input.ntyped++] = (unsigned char)ch;
            break;
        }
        case mouseDown:
            /* one button: Command- or Option-click is the right button */
            if (ev.modifiers & (cmdKey | optionKey)) {
                input.rmb = 1;
                input.rmb_pressed = 1;
            } else {
                input.lmb = 1;
                input.lmb_pressed = 1;
            }
            break;
        case mouseUp:
            if (input.rmb)
                input.rmb = 0;
            if (input.lmb) {
                input.lmb = 0;
                input.lmb_released = 1;
            }
            break;
        case osEvt:
            if (((ev.message >> 24) & 0xff) == 1 /* suspendResumeMessage */ && !(ev.message & 1) /* resumeFlag */) {
                memset(input.held, 0, sizeof(input.held));
                input.lmb = input.rmb = 0;
            }
            break;
        case kHighLevelEvent:
            AEProcessAppleEvent(&ev);
            break;
        }
    }

    /* keys held now, from the keyboard itself */
    GetKeys(kb);
    memset(held, 0, sizeof(held));
    for (i = 0; i < 128; i++) {
        if ((kb[i >> 3] >> (i & 7)) & 1) {
            int ak = mac_to_amiga[i];
            if (ak != 0xff)
                held[ak] = 1;
        }
    }
    memcpy(input.held, held, sizeof(held));
    if (!Button()) {
        if (input.lmb) {
            input.lmb = 0;
            input.lmb_released = 1;
        }
        input.rmb = 0;
    }

    GetMouse(&p); /* the window covers the screen, so local is global */
    p.h -= out_x;
    p.v -= out_y;
    if (scale_mode == 2) {
        p.h /= 2;
        p.v /= 2;
    } else if (scale_mode == 1) {
        p.h /= 2;
        p.v = (short)((long)p.v * SCR_H / 480);
    }
    input.mx = p.h < 0 ? 0 : p.h >= SCR_W ? SCR_W - 1 : p.h;
    input.my = p.v < 0 ? 0 : p.v >= SCR_H ? SCR_H - 1 : p.v;
}

/* ------------------------------------------------------------- main */

static pascal OSErr quit_handler(const AppleEvent *e, AppleEvent *r, long ref)
{
    (void)e;
    (void)r;
    (void)ref;
    quit_asked = 1;
    return noErr;
}

static int machine_ok(void)
{
    long cpu = 0, fpu = 0, qd = 0, sys = 0;
    Gestalt(gestaltSystemVersion, &sys);
    if (sys < 0x0700) {
        message("MX Bike needs System 7 or newer.");
        return 0;
    }
    Gestalt(gestaltProcessorType, &cpu);
    Gestalt('fpu ', &fpu); /* gestaltFPUType: 0 means none */
    if (cpu < gestalt68040 || fpu == 0) {
        message("MX Bike needs a 68040 with an FPU (a Quadra, Centris or Mac with a 68040 upgrade).");
        return 0;
    }
    Gestalt(gestaltQuickdrawVersion, &qd);
    if (qd < gestalt32BitQD) {
        message("MX Bike needs 32-bit Color QuickDraw.");
        return 0;
    }
    return 1;
}

int main(void)
{
    AppIO io;
    int run = 1, frames = 0, fps = 0, show_debug = 0;
    double last, fps_t0, t_app = 0, t_show = 0;
    char debug[40];

    InitGraf(&qd.thePort);
    InitFonts();
    InitWindows();
    InitMenus();
    TEInit();
    InitDialogs(NULL);
    InitCursor();
    FlushEvents(everyEvent, 0);
    AEInstallEventHandler(kCoreEventClass, kAEQuitApplication, NewAEEventHandlerUPP(quit_handler), 0, false);

    if (!machine_ok())
        return 0;

    /* the folder MX Bike is in */
    {
        ProcessSerialNumber psn;
        ProcessInfoRec info;
        FSSpec spec;
        psn.highLongOfPSN = 0;
        psn.lowLongOfPSN = kCurrentProcess;
        memset(&info, 0, sizeof(info));
        info.processInfoLength = sizeof(info);
        info.processAppSpec = &spec;
        if (GetProcessInformation(&psn, &info) == noErr) {
            app_vref = spec.vRefNum;
            app_dir = spec.parID;
        } else {
            WDPBRec wd;
            memset(&wd, 0, sizeof(wd));
            PBHGetVolSync(&wd);
            app_vref = wd.ioWDVRefNum;
            app_dir = wd.ioWDDirID;
        }
    }

    if (!app_init()) {
        message("Can't read the tracks in the tracks folder next to MX Bike.");
        return 0;
    }
    if (!open_display()) {
        close_display();
        message("MX Bike needs a colour screen that can show 256 colours, 640x480 or bigger.");
        return 0;
    }
    /* app_init() set the palette before the screen was ours */
    plat_set_palette(cur_pal, pal_n);
    audio_open();

    memset(&io, 0, sizeof(io));
    debug[0] = 0;
    last = fps_t0 = now_seconds();

    while (run && !quit_asked) {
        double now, t1, t2;
        float dt;

        poll_input(&show_debug);
        now = now_seconds();
        dt = (float)(now - last);
        if (dt > 0.25f)
            dt = 0.25f;
        last = now;

        io.fps = fps;
        io.sound_ok = audio_ok;
        io.debug = show_debug ? debug : NULL;
        run = app_frame(chunky, &input, dt, &io);
        engine_sound(io.rpm, io.load, io.engine_on, dt);
        t1 = now_seconds();
        present();
        t2 = now_seconds();

        t_app += t1 - now;
        t_show += t2 - t1;
        frames++;
        if (now - fps_t0 >= 1.0) {
            fps = (int)(frames / (now - fps_t0) + 0.5);
            sprintf(debug, "game %d show %d ms", (int)(t_app * 1000.0 / frames + 0.5),
                    (int)(t_show * 1000.0 / frames + 0.5));
            frames = 0;
            t_app = t_show = 0;
            fps_t0 = now;
        }
    }

    audio_close();
    close_display();
    FlushEvents(everyEvent, 0);
    return 0;
}
