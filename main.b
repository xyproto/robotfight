// Robot Fight: a small fighting game in Brim, a dialect of C.
// Press Ctrl+Space in Orbiton to build, or press it twice in rapid succession to build and run.
// Brim extras used here: const NAME = value, defer, or, cstr and for-each loops and println.

#include <SDL3/SDL.h>
#include <fluidsynth.h>

const W = 320;
const H = 180;
const FLOOR = 156;
const TOP = 24;
const GRAVITY = 0.25;
const MAX_STARS = 32;
const MAX_HATS = 8;
const MAX_BITS = 160;
const CELL = 6;
const ROBOT_W = 7 * CELL;
const ROBOT_H = 9 * CELL;
const GRID = 6;
const CELL_SIZE = 22;
const COLORS = 12;

typedef struct {
    float x, y, vx, vy, spin;
    bool alive;
} Shot;

typedef struct {
    float x, y, vx, vy, size;
    int life;
    Uint8 r, g, b;
} Bit;

typedef struct {
    float x, y, vy, walk, shown_hp;
    int hp, hurt, cooldown, jumps;
    bool moving, facing_right, grounded;
} Player;

typedef struct {
    float x, y, vy, tx, shown_hp;
    int hp, max_hp, hurt, timer, arm_up, jumps;
    bool grounded;
} Robot;

enum { CHOOSING,
    PLAYING,
    YOU_WIN,
    ROBOT_WINS };
enum { SHIRT,
    DRESS,
    CATSUIT,
    FURRY_SUIT,
    OVERALLS,
    HERO_SUIT,
    OUTFITS };
enum { NOTHING,
    SUNGLASSES,
    MONOCLE,
    MUSTACHE,
    SCARF,
    BOW_TIE,
    EYE_PATCH,
    FLOWER,
    FEATHER,
    ROSY_CHEEKS,
    BEARD,
    HEADPHONES,
    ACCESSORIES };

typedef struct {
    int skin, outfit, cloth, accessory;
} Look;

static SDL_Renderer* ren;
static Player players[2];
static Robot robot;
static Shot stars[MAX_STARS];
static Shot hats[MAX_HATS];
static Bit bits[MAX_BITS];
static float shake, shake_x, shake_y;
static int state, intro, frame, hats_thrown, hits;
static int pick, player_count = 1;
static Look look, looks[2];
static bool paused;

static const Uint8 skin_colors[COLORS][3] = {
    { 255, 226, 200 },
    { 246, 204, 160 },
    { 232, 182, 130 },
    { 208, 150, 100 },
    { 178, 120, 78 },
    { 140, 92, 58 },
    { 104, 68, 44 },
    { 72, 48, 34 },
    { 150, 220, 160 },
    { 140, 190, 250 },
    { 200, 170, 240 },
    { 236, 196, 70 },
};
static const Uint8 cloth_colors[COLORS][3] = {
    { 60, 110, 220 },
    { 230, 90, 160 },
    { 210, 50, 50 },
    { 60, 170, 80 },
    { 240, 140, 40 },
    { 140, 70, 200 },
    { 40, 170, 170 },
    { 240, 210, 50 },
    { 40, 40, 50 },
    { 235, 235, 240 },
    { 130, 80, 45 },
    { 160, 220, 40 },
};
static cstr cloth_names[COLORS] = { "blue", "pink", "red", "green", "orange", "purple",
    "teal", "yellow", "black", "white", "brown", "lime" };
static cstr outfit_names[OUTFITS] = { "shirt", "dress", "catsuit", "furry suit", "overalls", "hero suit" };
static cstr accessory_names[ACCESSORIES] = { "no extras", "sunglasses", "a monocle", "a mustache",
    "a scarf", "a bow tie", "an eye patch", "a flower",
    "a feather", "rosy cheeks", "a beard", "headphones" };

// Each square in the grid is a fighter with its own mix of skin, outfit, color and accessory
static Look look_at(int index)
{
    int row = index / GRID;
    return (Look) { index * 7 % COLORS, (index + row) % OUTFITS, index % COLORS, (index * 2 + row * 7) % ACCESSORIES };
}

// The robot, one square per character. a: antenna tip, e: eye, m: mouth, #: steel, |: antenna
static cstr robot_art[] = {
    "...a...",
    "...|...",
    ".#####.",
    ".#e#e#.",
    ".#mmm#.",
    "..###..",
    ".#####.",
    ".#####.",
    ".#...#.",
};

// --- FluidSynth Chiptune + Heavy Metal Sequencer (Zelda-style Contour Lead) ---

const RATE = 44100;
const BAR_STEPS = 8; // 4/4 time in eighth notes
const BARS = 4;
const STEPS = BAR_STEPS * BARS;
const CHUNK = 512;

const LEAD = 0;
const BASS = 1;
const FX = 2;
const ARP = 3;
const ECHO_L = 4;
const ECHO_R = 5;
const CHUG = 6;
const HARM = 7;
const DRUMS = 9;

// D Dorian / Aeolian "Zelda" heroic-mystical scale across 2 octaves (D4 to F6)
const ZELDA_LEN = 16;
static const Uint8 zelda_scale[ZELDA_LEN] = {
    62, 64, 65, 67, 69, 71, 72, // D4 E4 F4 G4 A4 B4 C5 (D Dorian)
    74, 76, 77, 79, 81, 82, 84, // D5 E5 F5 G5 A5 Bb5 C6 (Aeolian color on upper octave)
    86, 89 // D6 F6
};

// Metal Riff in D Minor / Dorian: D1 open-string pedal chugs with power-chord accents
static const Uint8 fight_bass[STEPS] = {
    38,
    38,
    50,
    38,
    38,
    41,
    38,
    45,
    34,
    34,
    46,
    34,
    34,
    41,
    34,
    43,
    36,
    36,
    48,
    36,
    36,
    43,
    36,
    45,
    38,
    38,
    45,
    45,
    43,
    41,
    40,
    45,
};

// 1 = open power chord ring, 0 = tight palm-muted guitar chug
static const Uint8 chug_accent[STEPS] = {
    1,
    0,
    1,
    0,
    0,
    1,
    0,
    1,
    1,
    0,
    1,
    0,
    0,
    1,
    1,
    0,
    1,
    0,
    1,
    0,
    0,
    1,
    0,
    1,
    1,
    0,
    1,
    0,
    1,
    1,
    1,
    1,
};

// Character Select: Heavy slow-burn riff in D Dorian
static const Uint8 menu_bass[STEPS] = {
    38,
    38,
    0,
    38,
    41,
    0,
    45,
    43,
    34,
    34,
    0,
    38,
    0,
    41,
    0,
    45,
    36,
    36,
    0,
    40,
    43,
    0,
    45,
    43,
    38,
    38,
    0,
    45,
    0,
    43,
    0,
    45,
};

// Power-chord & chiptune arpeggio roots per bar: Dm -> Bb -> C -> Dm
static const Uint8 fight_roots[BARS] = { 50, 46, 48, 50 };
static const Uint8 fight_chords[BARS][4] = {
    { 0, 7, 12, 15 }, // Dm power-chord + minor 3rd
    { 0, 7, 12, 16 }, // Bb power-chord + major 3rd
    { 0, 7, 12, 16 }, // C power-chord + major 3rd
    { 0, 7, 12, 14 }, // Dmadd9 shred stack
};
static const Uint8 menu_roots[BARS] = { 50, 46, 48, 50 };
static const Uint8 menu_chords[BARS][4] = {
    { 0, 7, 12, 15 },
    { 0, 7, 12, 14 },
    { 0, 7, 10, 12 },
    { 0, 7, 12, 15 },
};
static const Uint8 arp_pattern[4] = { 0, 1, 2, 1 };
static const Uint8 fill_toms[4] = { 48, 45, 43, 41 };

static const Uint8 win_tune[8] = { 62, 65, 69, 74, 0, 72, 74, 0 };
static const Uint8 lose_tune[8] = { 62, 0, 61, 0, 60, 0, 56, 0 };

static fluid_settings_t* settings;
static fluid_synth_t* synth;
static SDL_AudioStream* stream;
static SDL_AtomicInt song, fast;
static int step, tick, frames_left;
static int lead_note, bass_note, arp_note, echo_left_note, echo_right_note, harm_note, chug_notes[2];
static int playing_song = -1, echo_pos, echo_side, bend_ticks;
static int scale_idx = 4; // Current position in zelda_scale
static Uint8 echo_buf[3];
static bool sound_on = true;

// Generates the next note in an 8-step Zelda-style contour:
// [0..2]: travel up a bit -> [3..4]: down a bit -> [5..6]: jump up & hold -> [7]: small pause
static Uint8 next_zelda_note(int beat, bool fighting)
{
    int min_idx = fighting ? 2 : 0;
    int max_idx = fighting ? ZELDA_LEN - 1 : ZELDA_LEN - 4;
    switch (beat) {
    case 0: {
        // Anchor on a strong Zelda chord degree (D, F, A, D, F, A)
        static const int anchors[6] = { 0, 2, 4, 7, 9, 11 };
        scale_idx = anchors[SDL_rand(fighting ? 6 : 4)];
        return zelda_scale[scale_idx];
    }
    case 1:
    case 2:
        // Travel up a bit (+1 or +2 scale steps)
        scale_idx = SDL_min(scale_idx + 1 + SDL_rand(2), max_idx - 3);
        return zelda_scale[scale_idx];
    case 3:
    case 4:
        // Step down a bit (-1 or -2 scale steps)
        scale_idx = SDL_max(scale_idx - (1 + SDL_rand(2)), min_idx);
        return zelda_scale[scale_idx];
    case 5:
        // Heroic leap upward (+3 to +5 scale steps, e.g. 4th, 5th, or 6th)
        scale_idx = SDL_min(scale_idx + 3 + SDL_rand(3), max_idx);
        return zelda_scale[scale_idx];
    case 6:
        // Sustain the leap (or occasionally echo a step down in combat)
        if (fighting && SDL_rand(3) == 0) {
            scale_idx = SDL_max(scale_idx - 1, min_idx);
            return zelda_scale[scale_idx];
        }
        return 255; // Hold previous note
    default:
        // Beat 7: small pause before repeating the contour
        return 0;
    }
}

static void note(int channel, int* playing, int n, int velocity)
{
    if (*playing)
        fluid_synth_noteoff(synth, channel, *playing);
    *playing = n;
    if (n)
        fluid_synth_noteon(synth, channel, n, velocity);
}

static void chug_off(void)
{
    for (int i = 0; i < 2; i++) {
        if (chug_notes[i])
            fluid_synth_noteoff(synth, CHUG, chug_notes[i]);
        chug_notes[i] = 0;
    }
}

static void chug_on(int root, int velocity)
{
    chug_off();
    chug_notes[0] = root;
    chug_notes[1] = root + 7; // Power-chord fifth
    fluid_synth_noteon(synth, CHUG, chug_notes[0], velocity);
    fluid_synth_noteon(synth, CHUG, chug_notes[1], velocity - 12);
}

static void all_notes_off(void)
{
    note(LEAD, &lead_note, 0, 0);
    note(BASS, &bass_note, 0, 0);
    note(ARP, &arp_note, 0, 0);
    note(ECHO_L, &echo_left_note, 0, 0);
    note(ECHO_R, &echo_right_note, 0, 0);
    note(HARM, &harm_note, 0, 0);
    chug_off();
    fluid_synth_pitch_bend(synth, LEAD, 8192);
}

static void play_tick(void)
{
    int now = SDL_GetAtomicInt(&song);
    if (now != playing_song) {
        all_notes_off();
        for (int i = 0; i < 3; i++)
            echo_buf[i] = 0;
        echo_pos = 0;
        echo_side = 0;
        playing_song = now;
        step = 0;
        tick = 0;
    }

    if (now == YOU_WIN || now == ROBOT_WINS) {
        const Uint8* tune = now == YOU_WIN ? win_tune : lose_tune;
        if (tick == 0) {
            if (step == 0)
                fluid_synth_noteon(synth, DRUMS, now == YOU_WIN ? 49 : 41, 105);
            if (step < 8 && tune[step]) {
                note(LEAD, &lead_note, tune[step], 110);
                chug_on(tune[step] - 24, 95);
            } else if (step == 10) {
                note(LEAD, &lead_note, 0, 0);
                chug_off();
            }
            step = SDL_min(step + 1, 11);
        }
        tick ^= 1;
        return;
    }

    bool fighting = now == PLAYING;
    bool rage = SDL_GetAtomicInt(&fast) != 0;
    const Uint8* bass_pat = fighting ? fight_bass : menu_bass;
    int bar = step / BAR_STEPS;
    int beat = step % BAR_STEPS;

    // Release hammer-on pitch bend back to center
    if (bend_ticks > 0) {
        bend_ticks--;
        if (bend_ticks == 0)
            fluid_synth_pitch_bend(synth, LEAD, 8192);
    }

    if (tick == 0) {
        // Procedural Zelda-scale contour melody on distortion/chiptune lead
        Uint8 ln = next_zelda_note(beat, fighting);
        if (ln == 0) {
            note(LEAD, &lead_note, 0, 0);
            note(HARM, &harm_note, 0, 0);
        } else if (ln != 255) {
            int n = ln + (rage ? 12 : 0);
            fluid_synth_pitch_bend(synth, LEAD, fighting ? 6600 : 7500);
            bend_ticks = 1;
            note(LEAD, &lead_note, n, fighting ? 102 : 76);
            // Twin-guitar / 8-bit square harmony in rage mode or on the heroic leap
            if (fighting && (rage || beat == 5))
                note(HARM, &harm_note, n + (rage ? 7 : 12), rage ? 54 : 42);
            else
                note(HARM, &harm_note, 0, 0);
        }

        // Chiptune square-wave slapback echo panned left/right
        Uint8 echo = echo_buf[echo_pos];
        echo_buf[echo_pos] = (ln && ln != 255) ? ln : 0;
        echo_pos = (echo_pos + 1) % 3;
        if (echo) {
            int en = echo + (rage ? 12 : 0);
            if (echo_side)
                note(ECHO_R, &echo_right_note, en, fighting ? 44 : 28);
            else
                note(ECHO_L, &echo_left_note, en, fighting ? 44 : 28);
            echo_side ^= 1;
        } else {
            note(ECHO_L, &echo_left_note, 0, 0);
            note(ECHO_R, &echo_right_note, 0, 0);
        }

        // Electric bass + overdriven power-chord rhythm guitar
        Uint8 bn = bass_pat[step];
        if (bn) {
            bool accented = fighting ? (chug_accent[step] != 0) : (beat == 0 || beat == 4);
            note(BASS, &bass_note, bn, fighting ? (accented ? 112 : 88) : 82);
            chug_on(bn + 12, fighting ? (accented ? 98 : 74) : 64);
        } else {
            note(BASS, &bass_note, 0, 0);
            chug_off();
        }

        // Thrash / industrial metal drums
        if (fighting) {
            fluid_synth_noteon(synth, DRUMS, 36, beat % 2 == 0 ? 114 : 90);
            if (beat == 2 || beat == 6)
                fluid_synth_noteon(synth, DRUMS, 38, 108);
            fluid_synth_noteon(synth, DRUMS, beat == 7 ? 46 : 42, beat % 2 == 0 ? 52 : 36);
            if (step == 0 || (rage && step == 16))
                fluid_synth_noteon(synth, DRUMS, 49, 86);
            if (step >= 28)
                fluid_synth_noteon(synth, DRUMS, fill_toms[step - 28], 78);
        } else {
            if (beat == 0 || beat == 3 || beat == 4)
                fluid_synth_noteon(synth, DRUMS, 36, 86);
            if (beat == 2 || beat == 6)
                fluid_synth_noteon(synth, DRUMS, 38, 72);
            if (beat % 2 == 1)
                fluid_synth_noteon(synth, DRUMS, beat == 7 ? 46 : 42, 34);
        }
    } else {
        // Palm-muted 16th-note chug gating & double-bass kick rolls
        if (fighting) {
            if (!chug_accent[step]) {
                chug_off();
                if (bass_pat[step])
                    chug_on(bass_pat[step] + 12, 68);
            }
            if (rage)
                fluid_synth_noteon(synth, DRUMS, 36, 94);
            if (rage || beat == 7)
                fluid_synth_noteon(synth, DRUMS, 42, 32);
            if (step >= 30)
                fluid_synth_noteon(synth, DRUMS, 38, 92);
        }
    }

    // Classic 8-bit chiptune square-wave 16th-note arpeggio
    int sub = beat * 2 + tick;
    int root = fighting ? fight_roots[bar] : menu_roots[bar];
    int interval = fighting ? fight_chords[bar][arp_pattern[sub % 4]] : menu_chords[bar][arp_pattern[sub % 4]];
    int arp = root + interval + (sub >= 8 ? 12 : 0);
    note(ARP, &arp_note, arp, fighting ? 64 : 40);

    if (tick == 1)
        step = (step + 1) % STEPS;
    tick ^= 1;
}

// SDL calls this from its audio thread whenever it needs more sound
static void SDLCALL feed(void* userdata, SDL_AudioStream* s, int additional, int total)
{
    (void)userdata;
    (void)total;
    float buf[CHUNK * 2];
    int frames = additional / (int)(2 * sizeof(float));
    while (frames > 0) {
        if (frames_left == 0) {
            play_tick();
            int bpm = SDL_GetAtomicInt(&fast) ? 190 : (SDL_GetAtomicInt(&song) == PLAYING ? 162 : 118);
            frames_left = RATE * 60 / bpm / 4;
        }
        int n = SDL_min(frames, SDL_min(frames_left, CHUNK));
        fluid_synth_write_float(synth, n, buf, 0, 2, buf, 1, 2);
        SDL_PutAudioStreamData(s, buf, n * 2 * (int)sizeof(float));
        frames -= n;
        frames_left -= n;
    }
}

static void music_stop(void)
{
    SDL_DestroyAudioStream(stream);
    stream = NULL;
    if (synth)
        delete_fluid_synth(synth);
    synth = NULL;
    if (settings)
        delete_fluid_settings(settings);
    settings = NULL;
}

static void music_start(void)
{
    settings = new_fluid_settings();
    fluid_settings_setnum(settings, "synth.sample-rate", RATE);
    fluid_settings_setnum(settings, "synth.gain", 0.55);
    fluid_settings_setint(settings, "synth.dynamic-sample-loading", 1);
    fluid_settings_setint(settings, "synth.polyphony", 64);
    fluid_settings_setint(settings, "synth.reverb.active", 1);
    fluid_settings_setnum(settings, "synth.reverb.room-size", 0.3);
    fluid_settings_setnum(settings, "synth.reverb.damp", 0.45);
    fluid_settings_setnum(settings, "synth.reverb.width", 0.75);
    fluid_settings_setnum(settings, "synth.reverb.level", 0.25);
    fluid_settings_setint(settings, "synth.chorus.active", 1);
    fluid_settings_setnum(settings, "synth.chorus.level", 0.4);
    synth = new_fluid_synth(settings);
    if (fluid_synth_sfload(synth, "/usr/share/soundfonts/default.sf2", 1) == FLUID_FAILED) {
        SDL_Log("Could not load the soundfont, playing without sound");
        music_stop();
        return;
    }

    // Chiptune + Heavy Metal General MIDI patch map:
    fluid_synth_program_change(synth, LEAD, 30); // Distortion Guitar
    fluid_synth_program_change(synth, BASS, 34); // Electric Bass (pick)
    fluid_synth_program_change(synth, FX, 118); // Synth Drum (SFX)
    fluid_synth_program_change(synth, ARP, 80); // Lead 1 (square) - chiptune arp
    fluid_synth_program_change(synth, ECHO_L, 80); // Lead 1 (square) - chiptune echo L
    fluid_synth_program_change(synth, ECHO_R, 80); // Lead 1 (square) - chiptune echo R
    fluid_synth_program_change(synth, CHUG, 29); // Overdriven Guitar - rhythm power chords
    fluid_synth_program_change(synth, HARM, 81); // Lead 2 (sawtooth) - twin harmony

    fluid_synth_cc(synth, LEAD, 7, 115);
    fluid_synth_cc(synth, LEAD, 10, 74);
    fluid_synth_cc(synth, LEAD, 1, 42);

    fluid_synth_cc(synth, BASS, 7, 112);
    fluid_synth_cc(synth, BASS, 10, 64);

    fluid_synth_cc(synth, CHUG, 7, 94);
    fluid_synth_cc(synth, CHUG, 10, 52);

    fluid_synth_cc(synth, ARP, 7, 62);
    fluid_synth_cc(synth, ARP, 10, 42);

    fluid_synth_cc(synth, ECHO_L, 7, 46);
    fluid_synth_cc(synth, ECHO_L, 10, 24);

    fluid_synth_cc(synth, ECHO_R, 7, 46);
    fluid_synth_cc(synth, ECHO_R, 10, 104);

    fluid_synth_cc(synth, HARM, 7, 56);
    fluid_synth_cc(synth, HARM, 10, 86);

    fluid_synth_cc(synth, DRUMS, 7, 110);
    fluid_synth_cc(synth, DRUMS, 10, 64);

    SDL_AudioSpec spec = { SDL_AUDIO_F32, 2, RATE };
    stream = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec, feed, NULL);
    if (!stream) {
        SDL_Log("Could not open the audio device: %s", SDL_GetError());
        music_stop();
        return;
    }
    SDL_ResumeAudioStreamDevice(stream);
}

static void toggle_sound(void)
{
    sound_on = !sound_on;
    if (!stream)
        return;
    if (sound_on && !paused) {
        SDL_ResumeAudioStreamDevice(stream);
    } else {
        all_notes_off();
        SDL_PauseAudioStreamDevice(stream);
    }
}

static void toggle_pause(void)
{
    if (state != PLAYING)
        return;
    paused = !paused;
    if (!stream || !sound_on)
        return;
    if (paused) {
        all_notes_off();
        SDL_PauseAudioStreamDevice(stream);
    } else {
        SDL_ResumeAudioStreamDevice(stream);
    }
}

// A drum sound, or with channel FX a synth drum at the given pitch
static void sound(int channel, int n, int velocity)
{
    if (sound_on && stream)
        fluid_synth_noteon(synth, channel, n, velocity);
}

// --- Gameplay & Rendering ---

static void color(int r, int g, int b)
{
    SDL_SetRenderDrawColor(ren, (Uint8)r, (Uint8)g, (Uint8)b, 0xff);
}

static void box(float x, float y, float w, float h)
{
    SDL_RenderFillRect(ren, &(SDL_FRect) { x + shake_x, y + shake_y, w, h });
}

static void text(cstr s, float x, float y)
{
    SDL_RenderDebugText(ren, x + shake_x, y + shake_y, s);
}

static void centered(cstr s, float y)
{
    text(s, (W - 8 * (float)SDL_strlen(s)) / 2, y);
}

static void burst(float x, float y, int n, int r, int g, int b)
{
    for (Bit* p : bits) {
        if (n == 0)
            break;
        if (p->life > 0)
            continue;
        *p = (Bit) { x, y, SDL_randf() * 5 - 2.5f, -SDL_randf() * 4 - 1, 2 + (float)SDL_rand(3), 50 + SDL_rand(40),
            (Uint8)r, (Uint8)g, (Uint8)b };
        n--;
    }
}

static void reset(void)
{
    int robot_hp = player_count == 2 ? 150 : 100;
    players[0] = (Player) { .x = 30, .y = FLOOR - 30, .hp = 100, .shown_hp = 100, .jumps = 2, .facing_right = true, .grounded = true };
    players[1] = (Player) { .x = 90, .y = FLOOR - 30, .hp = 100, .shown_hp = 100, .jumps = 2, .facing_right = true, .grounded = true };
    looks[0] = look;
    looks[1] = look_at((pick + GRID * GRID / 2) % (GRID * GRID));
    robot = (Robot) { .x = 250, .y = FLOOR - ROBOT_H, .tx = 250, .hp = robot_hp, .max_hp = robot_hp, .shown_hp = (float)robot_hp, .timer = 60, .jumps = 2, .grounded = true };
    for (Shot* s : stars)
        s->alive = false;
    for (Shot* h : hats)
        h->alive = false;
    for (Bit* p : bits)
        p->life = 0;
    state = PLAYING;
    paused = false;
    if (stream && sound_on)
        SDL_ResumeAudioStreamDevice(stream);
    intro = 100;
    hits = hats_thrown = 0;
    println("Fighting the robot as a {{cloth_names[looks[0].cloth]}} {{outfit_names[looks[0].outfit]}} with {{accessory_names[looks[0].accessory]}}!");
    if (player_count == 2)
        println("Player 2 is a {{cloth_names[looks[1].cloth]}} {{outfit_names[looks[1].outfit]}} with {{accessory_names[looks[1].accessory]}}!");
}

static bool raging(void)
{
    return robot.hp <= robot.max_hp / 2;
}

static float robot_cx(void)
{
    return robot.x + ROBOT_W / 2.0f;
}

static float robot_cy(void)
{
    return robot.y + ROBOT_H / 2.0f;
}

static bool player_is_left(const Player* p)
{
    return p->x + 7 < robot_cx();
}

static Player* robot_target(void)
{
    Player* best = NULL;
    float best_d = 0;
    for (int i = 0; i < player_count; i++) {
        if (players[i].hp <= 0)
            continue;
        float d = SDL_fabsf(players[i].x + 7 - robot_cx());
        if (!best || d < best_d) {
            best = &players[i];
            best_d = d;
        }
    }
    return best ? best : &players[0];
}

static void throw_star(float x, float y, float angle, float speed)
{
    for (Shot* s : stars) {
        if (!s->alive) {
            *s = (Shot) { x, y, SDL_cosf(angle) * speed, SDL_sinf(angle) * speed, 0, true };
            return;
        }
    }
}

static void robot_attack(void)
{
    Player* target = robot_target();
    float hx = player_is_left(target) ? robot.x - CELL : robot.x + ROBOT_W + CELL;
    float hy = robot.y + 6 * CELL;
    float aim = SDL_atan2f(target->y + 15 - hy, target->x + 7 - hx);
    float speed = raging() ? 2.8f : 2.2f;
    robot.arm_up = 14;
    sound(DRUMS, 81, raging() ? 110 : 90);
    switch (SDL_rand(raging() ? 4 : 2)) {
    case 0:
        throw_star(hx, hy, aim, speed);
    case 1:
        for (int i = -1; i <= 1; i++)
            throw_star(hx, hy, aim + (float)i * 0.3f, speed);
    case 2:
        for (int i = 0; i < 8; i++)
            throw_star(robot_cx(), robot_cy(), (float)i * 0.785f + (float)frame * 0.01f, speed * 0.8f);
    default:
        throw_star(hx, hy, aim, speed * 1.4f);
        throw_star(hx, hy + CELL, aim, speed * 1.4f);
    }
}

static void throw_hat(Player* p)
{
    if (p->cooldown > 0)
        return;
    for (Shot* h : hats) {
        if (!h->alive) {
            float x = p->facing_right ? p->x + 16 : p->x - 2;
            float y = p->y + 13;
            float aim = SDL_atan2f(robot_cy() - y, robot_cx() - x);
            *h = (Shot) { x, y, SDL_cosf(aim) * 4.5f, SDL_sinf(aim) * 4.5f, 0, true };
            p->cooldown = 20;
            hats_thrown++;
            sound(DRUMS, 76, 100);
            return;
        }
    }
}

static void jump(Player* p)
{
    if (p->jumps == 0)
        return;
    p->vy = p->jumps == 2 ? -5.2f : -4.6f;
    p->grounded = false;
    sound(DRUMS, p->jumps == 2 ? 64 : 63, 100);
    p->jumps--;
    if (p->jumps == 0)
        burst(p->x + 7, p->y + 30, 6, 255, 255, 255);
}

static bool hits_player(const Player* p, float x, float y, float radius)
{
    float nx = SDL_clamp(x, p->x, p->x + 14);
    float ny = SDL_clamp(y, p->y, p->y + 30);
    float dx = x - nx, dy = y - ny;
    return dx * dx + dy * dy < radius * radius;
}

static void hurt_player(Player* p, int damage, float from_x)
{
    if (p->hp <= 0)
        return;
    p->hp -= damage;
    if (p->hp < 0)
        p->hp = 0;
    p->hurt = 60;
    p->x += p->x + 7 < from_x ? -10 : 10;
    shake = 4;
    sound(FX, 40, 120);
    sound(DRUMS, 57, 70);
}

static void update_player(Player* p, const bool* keys, SDL_Gamepad* pad, int scheme)
{
    if (p->hp <= 0)
        return;
    bool left, right, down;
    switch (scheme) {
    case 1:
        left = keys[SDL_SCANCODE_A];
        right = keys[SDL_SCANCODE_D];
        down = keys[SDL_SCANCODE_LSHIFT];
    case 2:
        left = keys[SDL_SCANCODE_LEFT];
        right = keys[SDL_SCANCODE_RIGHT];
        down = keys[SDL_SCANCODE_DOWN];
    default:
        left = keys[SDL_SCANCODE_LEFT] || keys[SDL_SCANCODE_A];
        right = keys[SDL_SCANCODE_RIGHT] || keys[SDL_SCANCODE_D];
        down = keys[SDL_SCANCODE_DOWN];
    }
    float dx = 0;
    if (left)
        dx -= 1;
    if (right)
        dx += 1;
    if (pad) {
        dx += (float)SDL_GetGamepadButton(pad, SDL_GAMEPAD_BUTTON_DPAD_RIGHT) - (float)SDL_GetGamepadButton(pad, SDL_GAMEPAD_BUTTON_DPAD_LEFT);
        dx += (float)SDL_GetGamepadAxis(pad, SDL_GAMEPAD_AXIS_LEFTX) / 32767.0f;
        down = down || SDL_GetGamepadButton(pad, SDL_GAMEPAD_BUTTON_DPAD_DOWN);
    }
    dx = SDL_clamp(dx, -1.0f, 1.0f);
    p->moving = SDL_fabsf(dx) > 0.25f;
    if (p->moving) {
        p->x += dx * 1.8f;
        p->walk += 0.25f;
    }
    p->x = SDL_clamp(p->x, 2.0f, W - 16.0f);
    p->vy += GRAVITY + (down && !p->grounded ? 0.35f : 0);
    p->y += p->vy;
    p->y = SDL_max(p->y, (float)TOP);
    p->grounded = p->y >= FLOOR - 30;
    if (p->grounded) {
        p->y = FLOOR - 30;
        p->vy = 0;
        p->jumps = 2;
    }
    p->facing_right = player_is_left(p);
    bool touching = p->x + 14 > robot.x && p->x < robot.x + ROBOT_W && p->y + 30 > robot.y + 2 * CELL && p->y < robot.y + ROBOT_H;
    if (touching && p->hurt == 0 && state == PLAYING && intro == 0) {
        hurt_player(p, 10, robot_cx());
        burst(p->x + 7, p->y + 15, 10, 60, 90, 220);
    }
    if (p->cooldown > 0)
        p->cooldown--;
    if (p->hurt > 0)
        p->hurt--;
}

static bool hat_coming(void)
{
    for (Shot h : hats) {
        if (h.alive && SDL_fabsf(h.x - robot_cx()) < 50 && (h.x < robot_cx()) == (h.vx > 0))
            return true;
    }
    return false;
}

static void robot_jump(float strength)
{
    robot.vy = -strength;
    robot.grounded = false;
    robot.jumps--;
    sound(FX, 34, 90);
}

static void update_robot(void)
{
    Player* target = robot_target();
    float speed = raging() ? 1.6f : 0.9f;
    if (SDL_fabsf(robot.x - robot.tx) < 2) {
        robot.tx = raging() && SDL_rand(3) == 0 ? target->x - ROBOT_W / 2.0f : 4 + (float)SDL_rand(W - ROBOT_W - 8);
        robot.tx = SDL_clamp(robot.tx, 4.0f, (float)(W - ROBOT_W - 4));
    } else {
        robot.x += robot.x < robot.tx ? speed : -speed;
    }
    if (intro == 0) {
        if (robot.grounded && (SDL_rand(raging() ? 70 : 160) == 0 || (hat_coming() && SDL_rand(4) == 0)))
            robot_jump(4.6f);
        else if (!robot.grounded && robot.jumps > 0 && robot.vy > -0.5f && SDL_rand(raging() ? 6 : 20) == 0)
            robot_jump(4.0f);
    }
    robot.vy += GRAVITY;
    robot.y += robot.vy;
    robot.y = SDL_max(robot.y, (float)TOP);
    float ground = FLOOR - ROBOT_H;
    if (robot.y >= ground) {
        if (robot.vy > 3) {
            shake = 3;
            burst(robot_cx(), FLOOR, 6, 120, 110, 100);
        }
        robot.y = ground;
        robot.vy = 0;
        robot.jumps = 2;
        robot.grounded = true;
    }
    if (intro == 0 && --robot.timer <= 0) {
        robot_attack();
        robot.timer = raging() ? 36 + SDL_rand(20) : 60 + SDL_rand(40);
    }
    if (robot.hurt > 0)
        robot.hurt--;
    if (robot.arm_up > 0)
        robot.arm_up--;
}

static void update_shots(void)
{
    for (Shot* s : stars) {
        if (!s->alive)
            continue;
        s->x += s->vx;
        s->y += s->vy;
        s->spin += 0.35f;
        if (s->x < -10 || s->x > W + 10 || s->y < -10 || s->y > FLOOR)
            s->alive = false;
        if (s->alive && state == PLAYING) {
            for (int i = 0; i < player_count; i++) {
                Player* p = &players[i];
                if (p->hp <= 0 || p->hurt > 0 || !hits_player(p, s->x, s->y, 5))
                    continue;
                s->alive = false;
                hurt_player(p, 12, s->x - s->vx * 4);
                burst(s->x, s->y, 14, 200, 205, 215);
                break;
            }
        }
    }
    for (Shot* h : hats) {
        if (!h->alive)
            continue;
        h->x += h->vx;
        h->y += h->vy;
        h->spin += 0.3f;
        if (h->x < -10 || h->x > W + 10 || h->y < -10 || h->y > FLOOR)
            h->alive = false;
        for (Shot* s : stars) {
            if (h->alive && s->alive && SDL_fabsf(h->x - s->x) < 8 && SDL_fabsf(h->y - s->y) < 8) {
                h->alive = s->alive = false;
                burst(s->x, s->y, 12, 220, 225, 235);
                sound(DRUMS, 54, 100);
            }
        }
        bool inside = h->x > robot.x && h->x < robot.x + ROBOT_W && h->y > robot.y + 2 * CELL && h->y < robot.y + ROBOT_H;
        if (h->alive && state == PLAYING && inside) {
            h->alive = false;
            robot.hp -= 5;
            robot.hurt = 8;
            hits++;
            shake = 2;
            sound(FX, 60 - robot.hp / 5, 110);
            burst(h->x, h->y, 5, 150, 160, 170);
        }
    }
    for (Bit* p : bits) {
        if (p->life <= 0)
            continue;
        p->life--;
        p->vy += 0.15f;
        p->x += p->vx;
        p->y += p->vy;
        if (p->y > FLOOR - p->size) {
            p->y = FLOOR - p->size;
            p->vy *= -0.4f;
            p->vx *= 0.7f;
        }
    }
}

static void check_winner(void)
{
    if (state != PLAYING)
        return;
    if (robot.hp <= 0) {
        robot.hp = 0;
        state = YOU_WIN;
        shake = 8;
        for (int i = 0; i < 6; i++)
            burst(robot_cx(), robot_cy(), 20, 140 + SDL_rand(80), 150, 160);
        sound(DRUMS, 49, 120);
        sound(FX, 30, 127);
    } else {
        bool alive = false;
        for (int i = 0; i < player_count; i++)
            if (players[i].hp > 0)
                alive = true;
        if (!alive) {
            state = ROBOT_WINS;
            shake = 6;
            for (int i = 0; i < player_count; i++)
                if (players[i].hp <= 0)
                    burst(players[i].x + 7, players[i].y + 15, 40, 60, 90, 220);
        }
    }
}

static void draw_background(void)
{
    for (int y = 0; y < FLOOR; y++) {
        float t = (float)y / FLOOR;
        color(40 + (int)(150 * t), 20 + (int)(60 * t), 80 - (int)(30 * t));
        box(0, (float)y, W, 1);
    }
    color(110, 50, 90);
    for (int i = 0; i < 12; i++)
        box((float)(i * 28), (float)(FLOOR - 12 - (i * 37) % 24), 24, 40);
    color(50, 40, 60);
    box(0, FLOOR, W, H - FLOOR);
    color(80, 64, 90);
    for (int x = -(frame / 2 % 16); x < W; x += 16)
        box((float)x, FLOOR + 2, 8, 2);
}

static void draw_tiny_hat(float x, float y, float tilt)
{
    color(20, 20, 24);
    box(x - 5, y + tilt, 11, 2);
    box(x - 3, y - 6, 7, 6);
    color(220, 40, 60);
    box(x - 3, y - 2, 7, 2);
}

static void draw_shuriken(float x, float y, float spin)
{
    color(200, 205, 215);
    for (int blade = 0; blade < 4; blade++) {
        float a = spin + (float)blade * 1.571f;
        for (int r = 1; r <= 6; r++) {
            float size = r < 3 ? 3 : (float)(7 - r) * 0.7f + 1;
            box(x + SDL_cosf(a) * (float)r - size / 2, y + SDL_sinf(a) * (float)r - size / 2, size, size);
        }
    }
    color(60, 60, 70);
    box(x - 1, y - 1, 2, 2);
}

static float fighter_x, fighter_y, fighter_scale;
static bool fighter_right;

// Draw one box of the fighter, mirrored when the fighter faces left
static void part(float off_x, float off_y, float w, float h)
{
    float x = fighter_right ? off_x : 14 - off_x - w;
    box(fighter_x + x * fighter_scale, fighter_y + off_y * fighter_scale, w * fighter_scale, h * fighter_scale);
}

static void rgb(const Uint8 c[3], float brightness)
{
    color(SDL_min((int)((float)c[0] * brightness), 255), SDL_min((int)((float)c[1] * brightness), 255),
        SDL_min((int)((float)c[2] * brightness), 255));
}

static void draw_accessory(Look l, bool after_hat)
{
    const Uint8* accent = cloth_colors[(l.cloth + 6) % COLORS];
    switch (after_hat ? l.accessory : -1 - l.accessory) {
    case -1 - SUNGLASSES:
        color(15, 15, 20);
        part(6, 4, 6, 2);
        part(3, 4, 3, 1);
        color(255, 255, 255);
        part(10, 4, 1, 1);
    case -1 - MONOCLE:
        color(230, 190, 60);
        part(7, 4, 4, 1);
        part(7, 7, 4, 1);
        part(7, 5, 1, 2);
        part(10, 5, 1, 2);
        part(7, 8, 1, 3);
    case -1 - MUSTACHE:
        color(70, 45, 30);
        part(7, 8, 4, 1);
        part(6, 9, 1, 1);
        part(11, 9, 1, 1);
    case -1 - SCARF:
        rgb(accent, 1);
        part(2, 9, 10, 2);
        part(3, 11, 3, 5);
    case -1 - BOW_TIE:
        color(200, 30, 40);
        part(6, 10, 3, 2);
        color(120, 20, 30);
        part(7, 10, 1, 2);
    case -1 - EYE_PATCH:
        color(15, 15, 20);
        part(3, 3, 8, 1);
        part(7, 4, 3, 3);
    case -1 - ROSY_CHEEKS:
        color(250, 130, 150);
        part(9, 7, 2, 1);
        part(5, 7, 1, 1);
    case -1 - BEARD:
        color(120, 80, 50);
        part(6, 7, 6, 3);
        part(7, 10, 4, 1);
    case FLOWER:
        color(250, 120, 180);
        part(9, -5, 3, 3);
        color(250, 230, 80);
        part(10, -4, 1, 1);
    case FEATHER:
        rgb(accent, 1);
        part(3, -9, 2, 5);
        part(2, -10, 1, 2);
        rgb(accent, 1.5f);
        part(4, -8, 1, 3);
    case HEADPHONES:
        color(40, 40, 50);
        part(3, -5, 9, 1);
        part(3, -5, 1, 8);
        part(11, -5, 1, 8);
        color(240, 80, 120);
        part(2, 3, 2, 4);
        part(11, 3, 2, 4);
    }
}

static void draw_fighter(Look l, float x, float y, float scale, bool facing_right, float step, bool throwing)
{
    fighter_x = x;
    fighter_y = y;
    fighter_scale = scale;
    fighter_right = facing_right;
    const Uint8* skin = skin_colors[l.skin];
    const Uint8* cloth = cloth_colors[l.cloth];
    const Uint8* accent = cloth_colors[(l.cloth + 6) % COLORS];
    const Uint8* sleeve = skin;
    float dark = 0.45f;
    switch (l.outfit) {
    case SHIRT:
        color(40, 40, 70);
        part(3 + step, 22, 3, 8);
        part(8 - step, 22, 3, 8);
        rgb(cloth, 1);
        part(2, 10, 10, 12);
        color(235, 235, 240);
        part(6, 10, 2, 3);
    case DRESS:
        rgb(skin, 1);
        part(4 + step * 0.5f, 24, 2, 6);
        part(8 - step * 0.5f, 24, 2, 6);
        color(40, 20, 30);
        part(3 + step * 0.5f, 29, 3, 1);
        part(8 - step * 0.5f, 29, 3, 1);
        rgb(cloth, 1);
        part(3, 10, 8, 7);
        part(2, 17, 10, 3);
        part(1, 20, 12, 3);
        part(0, 23, 14, 2);
        rgb(cloth, 1.5f);
        part(3, 16, 8, 1);
    case CATSUIT:
        rgb(cloth, dark);
        part(3 + step, 22, 3, 8);
        part(8 - step, 22, 3, 8);
        part(2, 10, 10, 12);
        part(-2, 17, 4, 1);
        part(-3, 12, 1, 6);
        part(1, -2, 2, 4);
        part(11, -2, 2, 4);
        rgb(cloth, 1);
        part(4, 11, 1, 10);
        part(4 + step, 23, 1, 6);
        sleeve = cloth;
    case FURRY_SUIT:
        dark = 1;
        rgb(cloth, 1);
        part(2 + step, 21, 4, 9);
        part(8 - step, 21, 4, 9);
        part(1, 9, 12, 13);
        part(-2, 16, 3, 3);
        part(-4, 12, 3, 5);
        part(1, -2, 3, 4);
        part(10, -2, 3, 4);
        part(2, 2, 1, 8);
        part(11, 2, 1, 8);
        color(240, 225, 200);
        part(4, 12, 6, 8);
        part(-4, 11, 2, 2);
        rgb(cloth, 0.7f);
        for (int i = 0; i < 6; i++)
            part((float)(1 + i * 2), (float)(9 + (i * 5) % 11), 1, 1);
        sleeve = cloth;
    case OVERALLS:
        color(245, 235, 200);
        part(2, 10, 10, 6);
        rgb(cloth, 1);
        part(3 + step, 20, 3, 9);
        part(8 - step, 20, 3, 9);
        part(2, 16, 10, 5);
        part(4, 12, 6, 5);
        part(3, 10, 1, 3);
        part(10, 10, 1, 3);
        color(250, 220, 60);
        part(4, 13, 1, 1);
        part(9, 13, 1, 1);
        color(50, 35, 30);
        part(3 + step, 29, 3, 1);
        part(8 - step, 29, 3, 1);
        dark = 2;
    default:
        rgb(accent, 1);
        part(-2, 10, 5, 15);
        part(-3, 20, 3, 6);
        rgb(cloth, 1);
        part(3 + step, 22, 3, 8);
        part(8 - step, 22, 3, 8);
        part(2, 10, 10, 12);
        color(250, 220, 60);
        part(2, 19, 10, 1);
        rgb(accent, 1);
        part(6, 12, 3, 3);
        part(3 + step, 27, 3, 3);
        part(8 - step, 27, 3, 3);
        sleeve = cloth;
    }
    if (l.outfit == OVERALLS)
        color(245, 235, 200);
    else
        rgb(sleeve, sleeve == cloth ? dark : 1);
    part(10, throwing ? 9 : 12, throwing ? 6 : 3, 3);
    rgb(skin, 1);
    part(throwing ? 16 : 13, throwing ? 9 : 12, 2, 3);
    part(3, 2, 8, 8);
    color(20, 20, 30);
    part(8, 5, 2, 2);
    draw_accessory(l, false);
    color(20, 20, 24);
    part(2, 2, 11, 2);
    part(4, -4, 7, 6);
    color(220, 40, 60);
    part(4, 0, 7, 2);
    draw_accessory(l, true);
}

// A tiny portrait of a fighter for the grid on the selection screen
static float icon_x, icon_y;

static void icon_box(float x, float y, float w, float h)
{
    box(icon_x + x * 2, icon_y + y * 2, w * 2, h * 2);
}

static void draw_icon(Look l, float x, float y)
{
    icon_x = x;
    icon_y = y;
    const Uint8* cloth = cloth_colors[l.cloth];
    const Uint8* accent = cloth_colors[(l.cloth + 6) % COLORS];
    color(30, 20, 50);
    icon_box(0, 0, 10, 10);
    if (l.outfit == HERO_SUIT) {
        rgb(accent, 1);
        icon_box(1, 6, 1, 4);
    }
    rgb(cloth, l.outfit == CATSUIT ? 0.45f : 1);
    if (l.outfit == FURRY_SUIT || l.outfit == CATSUIT) {
        icon_box(2, 1, 1, 2);
        icon_box(7, 1, 1, 2);
    }
    icon_box(2, 6, 6, 4);
    if (l.outfit == DRESS)
        icon_box(1, 8, 8, 2);
    if (l.outfit == OVERALLS) {
        color(245, 235, 200);
        icon_box(2, 6, 6, 1);
    }
    rgb(skin_colors[l.skin], 1);
    icon_box(3, 3, 4, 3);
    color(20, 20, 30);
    icon_box(5, 4, 1, 1);
    color(20, 20, 24);
    icon_box(3, 0, 4, 2);
    icon_box(2, 2, 6, 1);
    color(220, 40, 60);
    icon_box(3, 1, 4, 1);
    switch (l.accessory) {
    case SUNGLASSES:
    case EYE_PATCH:
        color(15, 15, 20);
        icon_box(4, 4, l.accessory == SUNGLASSES ? 3 : 2, 1);
    case MONOCLE:
        color(230, 190, 60);
        icon_box(5, 4, 1, 1);
    case MUSTACHE:
    case BEARD:
        color(l.accessory == BEARD ? 120 : 70, l.accessory == BEARD ? 80 : 45, 30);
        icon_box(4, 5, l.accessory == BEARD ? 3 : 2, 1);
    case SCARF:
        rgb(accent, 1);
        icon_box(2, 6, 6, 1);
    case BOW_TIE:
        color(200, 30, 40);
        icon_box(4, 6, 2, 1);
    case FLOWER:
        color(250, 120, 180);
        icon_box(7, 0, 2, 2);
    case FEATHER:
        rgb(accent, 1);
        icon_box(2, 0, 1, 2);
    case ROSY_CHEEKS:
        color(250, 130, 150);
        icon_box(6, 5, 1, 1);
    case HEADPHONES:
        color(240, 80, 120);
        icon_box(2, 3, 1, 2);
        icon_box(7, 3, 1, 2);
    }
}

static void draw_player(int i)
{
    Player* p = &players[i];
    if (state == ROBOT_WINS || p->hp <= 0 || (p->hurt > 0 && p->hurt / 4 % 2))
        return;
    float step = p->moving && p->grounded ? SDL_sinf(p->walk) * 3 : (p->grounded ? 0 : 2);
    draw_fighter(looks[i], p->x, p->y, 1, p->facing_right, step, p->cooldown > 12);
}

static void draw_robot(void)
{
    if (state == YOU_WIN)
        return;
    float wild = raging() ? 1.6f : 0.4f;
    float t = (float)frame / 60;
    int row = 0;
    for (cstr line : robot_art) {
        for (int col = 0; line[col]; col++) {
            char c = line[col];
            if (c == '.')
                continue;
            float jx = SDL_sinf(t * 13 + (float)(row * 7 + col)) * wild;
            float jy = SDL_cosf(t * 11 + (float)(col * 5 + row)) * wild;
            if (robot.hurt > 0)
                color(255, 255, 255);
            else if (c == 'e')
                color(255, raging() ? 40 : 230, 40);
            else if (c == 'm')
                color(frame / 8 % 2 ? 30 : 200, 30, 30);
            else if (c == 'a')
                color(255, frame / 15 % 2 ? 60 : 200, 60);
            else if (c == '|')
                color(90, 90, 100);
            else
                color(130 + (row * 13 + col * 7) % 40, 140, 155);
            box(robot.x + (float)(col * CELL) + jx, robot.y + (float)(row * CELL) + jy, CELL - 1, CELL - 1);
        }
        row++;
    }
    float shoulder = robot.y + 6 * CELL;
    Player* target = robot_target();
    int throwing_side = player_is_left(target) ? 0 : 1;
    for (int side = 0; side < 2; side++) {
        float base = side ? robot.x + ROBOT_W : robot.x - CELL;
        float swing = SDL_sinf(t * (raging() ? 18 : 7) + (float)side * 2) * (raging() ? 1.2f : 0.5f);
        if (side == throwing_side && robot.arm_up > 0)
            swing = -1.4f;
        else if (!robot.grounded)
            swing = -0.9f;
        for (int i = 0; i < 3; i++) {
            float a = 1.57f + swing;
            float dx = SDL_cosf(a) * (float)(i * CELL) * (side ? 1 : -1);
            float dy = SDL_sinf(a) * (float)(i * CELL);
            color(robot.hurt > 0 ? 255 : 110, robot.hurt > 0 ? 255 : 120, robot.hurt > 0 ? 255 : 135);
            box(base + dx, shoulder + dy, CELL - 1, CELL - 1);
        }
    }
}

static void draw_shots(void)
{
    for (Shot s : stars) {
        if (s.alive)
            draw_shuriken(s.x, s.y, s.spin);
    }
    for (Shot h : hats) {
        if (h.alive)
            draw_tiny_hat(h.x, h.y, SDL_sinf(h.spin) * 2);
    }
    for (Bit p : bits) {
        if (p.life > 0) {
            color(p.r, p.g, p.b);
            box(p.x, p.y, p.size, p.size);
        }
    }
}

static void life_bar(float x, float y, int hp, int max_hp, float shown, bool right_side)
{
    color(255, 255, 255);
    box(x - 1, y, 122, 9);
    color(60, 10, 20);
    box(x, y + 1, 120, 7);
    float scale = 120.0f / (float)max_hp;
    float w = scale * shown, now = scale * (float)hp;
    color(255, 220, 60);
    box(right_side ? x + 120 - w : x, y + 1, w, 7);
    if (right_side)
        color(255, 120, 30);
    else
        color(60, 220, 90);
    box(right_side ? x + 120 - now : x, y + 1, now, 7);
}

static void draw_hud(void)
{
    color(255, 255, 255);
    if (player_count == 2) {
        text("1P", 0, 3);
        text("2P", 0, 14);
        life_bar(18, 2, players[0].hp, 100, players[0].shown_hp, false);
        life_bar(18, 13, players[1].hp, 100, players[1].shown_hp, false);
    } else {
        text("YOU", 8, 2);
        life_bar(8, 11, players[0].hp, 100, players[0].shown_hp, false);
    }
    text("ROBOT", W - 48, 2);
    life_bar(W - 128, 11, robot.hp, robot.max_hp, robot.shown_hp, true);
    centered("VS", 12);
    if (paused)
        centered("PAUSED", 60);
    else if (intro > 0)
        centered(intro > 40 ? "READY?" : "FIGHT!", 60);
    else if (state == YOU_WIN)
        centered("You win!", 60);
    else if (state == ROBOT_WINS)
        centered("Robot wins!", 60);
    if (state != PLAYING) {
        centered("Enter: fight again  Esc: quit", 76);
        centered("C: choose another fighter", 88);
    }
    color(200, 190, 220);
    if (player_count == 2) {
        centered("P1: A/D move  W jump  F hat", H - 22);
        centered("P2: arrows move  Up jump  Space hat  U: mute", H - 10);
    } else {
        centered("Arrows move  Up jump  Space hat  U mute", H - 10);
    }
}

static void text_around(cstr s, float center, float y)
{
    text(s, center - 4 * (float)SDL_strlen(s), y);
}

static void draw_choosing(void)
{
    draw_background();
    color(255, 255, 255);
    centered("ROBOT FIGHT: Choose your fighter", 2);
    char line[48];
    SDL_snprintf(line, sizeof line, "%s1: 1P%s  %s2: 2P%s  U: sound %s", player_count == 1 ? "[" : "",
        player_count == 1 ? "]" : "", player_count == 2 ? "[" : "", player_count == 2 ? "]" : "",
        sound_on ? "on" : "off");
    color(200, 190, 220);
    centered(line, 13);
    color(30, 20, 50);
    box(14, 22, 122, 122);
    float bounce = SDL_fabsf(SDL_sinf((float)frame * 0.08f)) * 6;
    draw_fighter(look, 54, 52 - bounce, 3, true, 0, frame / 90 % 2 == 1);
    SDL_snprintf(line, sizeof line, "%s %s", cloth_names[look.cloth], outfit_names[look.outfit]);
    color(255, 220, 60);
    text_around(line, 75, 148);
    if (look.accessory == NOTHING)
        SDL_snprintf(line, sizeof line, "keeping it simple");
    else
        SDL_snprintf(line, sizeof line, "with %s", accessory_names[look.accessory]);
    text_around(line, 75, 158);
    color(20, 12, 34);
    box(168, 22, GRID * CELL_SIZE + 4, GRID * CELL_SIZE + 4);
    for (int i = 0; i < GRID * GRID; i++) {
        float x = 172 + (float)(i % GRID * CELL_SIZE), y = 26 + (float)(i / GRID * CELL_SIZE);
        if (i == pick) {
            color(255, frame / 8 % 2 ? 255 : 220, 60);
            box(x - 2, y - 2, 24, 24);
        }
        draw_icon(look_at(i), x, y);
    }
    color(200, 190, 220);
    centered("Arrows: choose  Enter: fight  Esc: quit", H - 10);
}

static void move_pick(int dx, int dy)
{
    int col = (pick % GRID + dx + GRID) % GRID, row = (pick / GRID + dy + GRID) % GRID;
    pick = row * GRID + col;
    look = look_at(pick);
    sound(DRUMS, dx ? 76 : 77, 70);
}

static void begin_choosing(void)
{
    state = CHOOSING;
    paused = false;
    if (stream && sound_on)
        SDL_ResumeAudioStreamDevice(stream);
    look = look_at(pick);
    for (Bit* p : bits)
        p->life = 0;
}

static int fail(cstr what)
{
    SDL_Log("%s failed: %s", what, SDL_GetError());
    return 1;
}

int main(void)
{
    SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO | SDL_INIT_GAMEPAD) or return fail("SDL_Init");
    defer SDL_Quit();
    music_start();
    defer music_stop();

    SDL_Window* window = NULL;
    SDL_CreateWindowAndRenderer("Robot Fight", W * 3, H * 3, SDL_WINDOW_RESIZABLE, &window, &ren) or return fail("SDL_CreateWindowAndRenderer");
    defer SDL_DestroyWindow(window);
    defer SDL_DestroyRenderer(ren);
    SDL_SetRenderLogicalPresentation(ren, W, H, SDL_LOGICAL_PRESENTATION_LETTERBOX);
    SDL_SetRenderVSync(ren, 1);
    SDL_HideCursor();

    SDL_Gamepad* pad = NULL;
    defer
    {
        if (pad)
            SDL_CloseGamepad(pad);
    }

    pick = SDL_rand(GRID * GRID);
    begin_choosing();
    const Uint64 step = SDL_NS_PER_SECOND / 60;
    Uint64 prev = SDL_GetTicksNS(), lag = 0;
    for (bool running = true; running;) {
        Uint64 now = SDL_GetTicksNS();
        lag = SDL_min(lag + now - prev, step * 15);
        prev = now;

        SDL_Event event;
        while (SDL_PollEvent(&event)) {
            if (event.type == SDL_EVENT_QUIT) {
                running = false;
            } else if (event.type == SDL_EVENT_GAMEPAD_ADDED && !pad) {
                pad = SDL_OpenGamepad(event.gdevice.which);
            } else if (event.type == SDL_EVENT_GAMEPAD_REMOVED && pad && SDL_GetGamepadID(pad) == event.gdevice.which) {
                SDL_CloseGamepad(pad);
                pad = NULL;
            } else if (event.type == SDL_EVENT_GAMEPAD_BUTTON_DOWN) {
                int button = event.gbutton.button;
                if (state == CHOOSING) {
                    if (button == SDL_GAMEPAD_BUTTON_DPAD_UP)
                        move_pick(0, -1);
                    else if (button == SDL_GAMEPAD_BUTTON_DPAD_DOWN)
                        move_pick(0, 1);
                    else if (button == SDL_GAMEPAD_BUTTON_DPAD_LEFT)
                        move_pick(-1, 0);
                    else if (button == SDL_GAMEPAD_BUTTON_DPAD_RIGHT)
                        move_pick(1, 0);
                    else if (button == SDL_GAMEPAD_BUTTON_SOUTH || button == SDL_GAMEPAD_BUTTON_START)
                        reset();
                } else if (state == PLAYING) {
                    if (button == SDL_GAMEPAD_BUTTON_START)
                        toggle_pause();
                    else if (!paused && button == SDL_GAMEPAD_BUTTON_SOUTH)
                        jump(&players[0]);
                    else if (!paused && (button == SDL_GAMEPAD_BUTTON_WEST || button == SDL_GAMEPAD_BUTTON_EAST) && intro == 0)
                        throw_hat(&players[0]);
                } else if (button == SDL_GAMEPAD_BUTTON_NORTH || button == SDL_GAMEPAD_BUTTON_BACK) {
                    begin_choosing();
                } else if (button == SDL_GAMEPAD_BUTTON_SOUTH || button == SDL_GAMEPAD_BUTTON_START) {
                    reset();
                }
            } else if (event.type == SDL_EVENT_KEY_DOWN && !event.key.repeat) {
                switch (event.key.key) {
                case SDLK_ESCAPE:
                    running = false;
                case SDLK_RETURN:
                    if (event.key.mod & SDL_KMOD_ALT)
                        SDL_SetWindowFullscreen(window, !(SDL_GetWindowFlags(window) & SDL_WINDOW_FULLSCREEN));
                    else if (state != PLAYING)
                        reset();
                case SDLK_SPACE:
                case SDLK_X:
                case SDLK_LCTRL:
                    if (state == CHOOSING)
                        reset();
                    else if (state == PLAYING && !paused && intro == 0) {
                        if (player_count == 2)
                            throw_hat(&players[1]);
                        else
                            throw_hat(&players[0]);
                    }
                case SDLK_F:
                    if (state == PLAYING && !paused && intro == 0)
                        throw_hat(&players[0]);
                case SDLK_UP:
                    if (state == CHOOSING)
                        move_pick(0, -1);
                    else if (state == PLAYING && !paused) {
                        if (player_count == 2)
                            jump(&players[1]);
                        else
                            jump(&players[0]);
                    }
                case SDLK_W:
                    if (state == CHOOSING)
                        move_pick(0, -1);
                    else if (state == PLAYING && !paused)
                        jump(&players[0]);
                case SDLK_DOWN:
                    if (state == CHOOSING)
                        move_pick(0, 1);
                case SDLK_LEFT:
                case SDLK_A:
                    if (state == CHOOSING)
                        move_pick(-1, 0);
                case SDLK_RIGHT:
                case SDLK_D:
                    if (state == CHOOSING)
                        move_pick(1, 0);
                case SDLK_1:
                    if (state == CHOOSING)
                        player_count = 1;
                case SDLK_2:
                    if (state == CHOOSING)
                        player_count = 2;
                case SDLK_P:
                    toggle_pause();
                case SDLK_U:
                    toggle_sound();
                case SDLK_C:
                    if (state == YOU_WIN || state == ROBOT_WINS)
                        begin_choosing();
                }
            }
        }

        for (; lag >= step; lag -= step) {
            if (paused)
                continue;
            frame++;
            SDL_SetAtomicInt(&song, state);
            SDL_SetAtomicInt(&fast, state == PLAYING && raging());
            if (state == CHOOSING)
                continue;
            if (intro > 0 && --intro == 40)
                sound(DRUMS, 49, 110);
            const bool* keys = SDL_GetKeyboardState(NULL);
            if (state != ROBOT_WINS) {
                if (player_count == 2) {
                    update_player(&players[0], keys, pad, 1);
                    update_player(&players[1], keys, NULL, 2);
                } else {
                    update_player(&players[0], keys, pad, 0);
                }
            }
            if (state != YOU_WIN)
                update_robot();
            update_shots();
            check_winner();
            for (int i = 0; i < player_count; i++)
                players[i].shown_hp += ((float)players[i].hp - players[i].shown_hp) * 0.05f;
            robot.shown_hp += ((float)robot.hp - robot.shown_hp) * 0.05f;
            shake *= 0.85f;
            shake_x = (SDL_randf() - 0.5f) * shake;
            shake_y = (SDL_randf() - 0.5f) * shake;
        }

        if (state == CHOOSING) {
            draw_choosing();
        } else {
            draw_background();
            draw_robot();
            for (int i = 0; i < player_count; i++)
                draw_player(i);
            draw_shots();
            draw_hud();
        }
        SDL_RenderPresent(ren);
    }
    return 0;
}
