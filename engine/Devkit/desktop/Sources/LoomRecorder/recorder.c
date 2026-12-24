#include "recorder.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { block_limit = 1 << 16, line_limit = 512, look_limit = 400 };

typedef struct {
    char *text;
    uint32_t bytes, lines;
    uint32_t start[line_limit], end[line_limit];
    float size, advance;
    char look[look_limit];
    size_t looked;
    bool truncated;
} Block;

static Block *blocks[block_limit];
static uint32_t last_block;
static Block *draft;

static bool leads(char byte) { return ((unsigned char)byte & 0xc0) != 0x80; }

static float width(const Block *block, uint32_t start, uint32_t end) {
    uint32_t count = 0;
    for (uint32_t i = start; i < end; i++) count += leads(block->text[i]);
    return (float)count * block->advance;
}

static void line(Block *block, uint32_t start, uint32_t end) {
    block->start[block->lines] = start;
    block->end[block->lines++] = end;
}

void loom_text_begin(void) { draft = calloc(1, sizeof(Block)); }

void loom_text_span(const char *text, const char *family, float size, float weight, uint32_t flags, uint32_t color, uint32_t background, float kern) {
    uint32_t added = (uint32_t)strlen(text);
    draft->text = realloc(draft->text, draft->bytes + added + 1);
    memcpy(draft->text + draft->bytes, text, added + 1);
    draft->bytes += added;
    if (size > draft->size) draft->size = size;
    if (size * 0.52f + kern > draft->advance) draft->advance = size * 0.52f + kern;
    if (draft->looked < look_limit) {
        draft->looked += (size_t)snprintf(draft->look + draft->looked, look_limit - draft->looked, " [%s %.2f %.1f %u %08x %08x %.2f]", family, size, weight, flags, color, background, kern);
    }
}

void loom_text_attachment(const char *text, float size, float added) {
    loom_text_span(text, "attachment", size, added, 0, 0, 0, 0);
}

uint32_t loom_text_end(float max, uint32_t limit, uint32_t truncation, float indent) {
    Block *block = draft;
    if (!block->text) block->text = calloc(1, 1);
    uint32_t rows = limit == 0 || limit > line_limit ? line_limit : limit;
    uint32_t start = 0, space = 0;
    for (uint32_t i = 0; i < block->bytes; i++) {
        char byte = block->text[i];
        if (byte == ' ') space = i + 1;
        bool full = max > 0 && leads(byte) && byte != ' ' && width(block, start, i) + block->advance > max && i > start;
        if (byte != '\n' && !full) continue;
        uint32_t next = byte == '\n' ? i + 1 : space > start ? space : i;
        if (block->lines + 1 == rows) {
            block->truncated = true;
            line(block, start, i);
            blocks[++last_block % block_limit] = block;
            return last_block;
        }
        line(block, start, byte == '\n' ? i : next);
        start = next;
    }
    line(block, start, block->bytes);
    blocks[++last_block % block_limit] = block;
    return last_block;
}

void loom_text_free(uint32_t id) {
    Block *block = blocks[id % block_limit];
    if (!block) return;
    free(block->text);
    free(block);
    blocks[id % block_limit] = NULL;
}

static const Block *found(uint32_t id) { return blocks[id % block_limit]; }

uint32_t loom_text_lines(uint32_t id) { return found(id)->lines; }
bool loom_text_truncated(uint32_t id) { return found(id)->truncated; }
float loom_text_ascent(uint32_t id) { return found(id)->size * 0.95f; }
float loom_text_descent(uint32_t id) { return found(id)->size * 0.24f; }
float loom_text_line_width(uint32_t id, uint32_t row) { return width(found(id), found(id)->start[row], found(id)->end[row]); }
uint32_t loom_text_line_start(uint32_t id, uint32_t row) { return found(id)->start[row]; }
uint32_t loom_text_line_end(uint32_t id, uint32_t row) { return found(id)->end[row]; }
float loom_text_x(uint32_t id, uint32_t row, uint32_t byte) { return width(found(id), found(id)->start[row], byte); }

uint32_t loom_text_byte(uint32_t id, uint32_t row, float x) {
    const Block *block = found(id);
    uint32_t byte = block->start[row];
    while (byte < block->end[row] && width(block, block->start[row], byte) + block->advance / 2 < x) {
        do byte++;
        while (byte < block->end[row] && !leads(block->text[byte]));
    }
    return byte;
}

void loom_text_paint(uint32_t id, uint32_t row, float x, float baseline, float scale, float opacity, bool tinted, uint32_t color) {
    const Block *block = found(id);
    printf("text %.3f %.3f %.3f %.3f %d %08x \"%.*s\"%s\n", x, baseline, scale, opacity, tinted, color, (int)(block->end[row] - block->start[row]), block->text + block->start[row], block->look);
}

void loom_clip_push(float x, float y, float w, float h) { printf("clip %.3f %.3f %.3f %.3f\n", x, y, w, h); }
void loom_clip_pop(void) { printf("unclip\n"); }
void loom_gradient(float angle) { printf("gradient %.3f\n", angle); }
void loom_gradient_stop(float at, uint32_t color) { printf("stop %.3f %08x\n", at, color); }

void loom_quad(float x, float y, float w, float h, float tl, float tr, float br, float bl, uint32_t color, float border, uint32_t border_color) {
    printf("quad %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %08x %.3f %08x\n", x, y, w, h, tl, tr, br, bl, color, border, border_color);
}

void loom_shadow(float x, float y, float w, float h, float radius, float dx, float dy, float blur, float spread, bool inset, uint32_t color) {
    printf("shadow %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %d %08x\n", x, y, w, h, radius, dx, dy, blur, spread, inset, color);
}

void loom_path_begin(void) { printf("path\n"); }
void loom_path_move(float x, float y) { printf("move %.3f %.3f\n", x, y); }
void loom_path_line(float x, float y) { printf("line %.3f %.3f\n", x, y); }
void loom_path_cubic(float ax, float ay, float bx, float by, float x, float y) { printf("cubic %.3f %.3f %.3f %.3f %.3f %.3f\n", ax, ay, bx, by, x, y); }
void loom_path_close(void) { printf("close\n"); }
void loom_path_dash(float length) { printf("dash %.3f\n", length); }
void loom_path_fill(uint32_t color, bool even_odd) { printf("fill %08x %d\n", color, even_odd); }
void loom_path_stroke(uint32_t color, float line, uint32_t cap, uint32_t join) { printf("stroke %08x %.3f %u %u\n", color, line, cap, join); }

static uint32_t images;

uint32_t loom_image_open(const char *path) {
    const char *name = strrchr(path, '/');
    printf("open %s\n", name ? name + 1 : path);
    return ++images;
}

uint32_t loom_image_state(uint32_t id) { return 1; }
uint32_t loom_image_width(uint32_t id) { return 80; }
uint32_t loom_image_height(uint32_t id) { return 60; }
double loom_image_duration(uint32_t id) { return 2; }

bool loom_image_paint(uint32_t id, double time, float x, float y, float w, float h, float ix, float iy, float iw, float ih, float tl, float tr, float br, float bl, uint32_t tint, float opacity) {
    printf("image %u %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %08x %.3f\n", id, time, x, y, w, h, ix, iy, iw, ih, tl, tr, br, bl, tint, opacity);
    return true;
}

void loom_cursor(uint32_t kind) { printf("cursor %u\n", kind); }
bool loom_access_active(void) { return true; }

void loom_access_node(uint64_t id, uint32_t part, LoomAccessNode node, const char *label, const char *value, const char *help) {
    printf("node %.3f %.3f %.3f %.3f %u %u %.3f %.3f %.3f \"%s\" \"%s\" \"%s\"\n", node.x, node.y, node.w, node.h, node.role, node.flags, node.value, node.low, node.high, label, value, help);
}

void loom_access_action(const char *name) { printf("action %s\n", name); }
void loom_host_redraw(void) {}
void loom_host_wake(double seconds) {}
void loom_host_attend(void (*work)(void)) {}
void loom_host_signal(void) {}
void loom_host_copy(const char *text) { printf("copy %s\n", text); }
void loom_host_open_url(const char *url) { printf("url %s\n", url); }
void loom_host_field(uint32_t session, const char *text, bool secure, uint32_t anchor, uint32_t caret, uint32_t marked_start, uint32_t marked_end, float x, float y, float w, float h) {
    printf("field \"%s\" %d %u %u %.3f %.3f %.3f %.3f\n", text, secure, anchor, caret, x, y, w, h);
}
