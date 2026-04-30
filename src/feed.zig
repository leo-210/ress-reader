const nc = @cImport({
    @cInclude("ncurses.h");
});

const std = @import("std");
const util = @import("./util.zig");

const offset = 4;

pub const Item = struct {
    title: [*:0]const u8,
    desc: [*:0]const u8,
    y: c_int = 0,
};

pub const Feed = struct {
    win: ?*nc.WINDOW,
    width: c_int,
    height: c_int,
    items: []*Item,
    selected: u32 = 0,
    top_item: u32 = 0,
    bottom_item: u32 = 0,
};

pub fn initFeed(height: c_int, width: c_int, y: c_int, x: c_int, n_items: u32, allocator: std.mem.Allocator) Feed {
    const win = nc.newwin(height, width, y, x);

    _ = nc.keypad(win, true);

    _ = nc.box(win, 0, 0);

    const items = allocator.alloc(*Item, n_items) catch @panic("out of memory");

    const f: Feed = .{
        .win = win,
        .width = width - 2,
        .height = height - 2,
        .items = items,
    };

    return f;
}

fn wrapText(text: [*:0]const u8, width: c_int, allocator: std.mem.Allocator) [*:0]u8 {
    const len = util.strLen(text);

    const cpy: [*:0]u8 = allocator.allocSentinel(u8, len, 0) catch @panic("fatal : out of memory");

    var last_space: u64 = 0;
    var line_counter: u64 = 0;

    for (0..len) |i| {
        cpy[i] = text[i];

        if (text[i] == ' ' or text[i] == '\n') {
            last_space = i;
        }
        line_counter += 1;

        if (line_counter > width) {
            if (text[last_space] == ' ' or text[last_space] == '\n') {
                cpy[last_space] = 0;
                line_counter = i - last_space;
                last_space = i;
            } // else, do not wrap and everything will not be looking good
        }
    }

    return cpy;
}

fn printWrappedText(text: [*:0]const u8, len: u64, x: c_int, y: c_int, win: ?*nc.WINDOW) c_int {
    var lines: c_int = 0;
    var start: u64 = 0;

    for (0..(len + 1)) |i| {
        if (text[i] == 0) {
            const to_print = text[start.. :0];

            _ = nc.mvwprintw(win, y + lines, x, to_print);

            lines += 1;
            start = i + 1;
        }
    }

    return lines;
}

fn printItem(item: *Item, feed: Feed, allocator: std.mem.Allocator) c_int {
    const y = item.y - feed.items[feed.top_item].y + 1;

    _ = nc.mvwprintw(feed.win, y, 1, " *  ");

    var lines: c_int = 0;

    const title_len = util.strLen(item.title);
    const desc_len = util.strLen(item.desc);

    const wrapped_title = wrapText(item.title, feed.width - offset, allocator);
    // TODO vraiment bien free le truc
    defer allocator.free(std.mem.span(wrapped_title));

    const wrapped_desc = wrapText(item.desc, feed.width - offset, allocator);
    defer allocator.free(std.mem.span(wrapped_desc));

    lines += printWrappedText(wrapped_title, title_len, offset + 1, y, feed.win) + 1;
    lines += printWrappedText(wrapped_desc, desc_len, offset + 1, y + lines, feed.win);

    return lines;
}

pub fn printFeed(feed: Feed, allocator: std.mem.Allocator) void {
    _ = nc.werase(feed.win);
    _ = nc.box(feed.win, 0, 0);

    const top_y = feed.items[feed.top_item].y;

    var lines: c_int = 0;

    for (feed.top_item..feed.items.len) |i| {
        feed.items[i].y = top_y + lines;

        if (lines > feed.height) {
            break;
        }

        lines += printItem(feed.items[i], feed, allocator) + 1;
    }

    _ = nc.wrefresh(feed.win);
}

pub fn moveCursor(feed: Feed) void {
    const x = 2;
    const y = feed.items[feed.selected].y - feed.items[feed.top_item].y + 1;

    _ = nc.wmove(feed.win, y, x);
}

pub fn loop(f: *Feed, c: c_int, allocator: std.mem.Allocator) void {
    switch (c) {
        nc.KEY_DOWN => {
            if (f.selected < f.bottom_item) {
                f.selected += 1;
            } else if (f.selected < f.items.len - 1) {
                f.selected += 1;
                f.top_item += 1;

                printFeed(f.*, allocator);
            } else {
                // TODO indicate that it is the end of the feed
                return;
            }
        },
        nc.KEY_UP => {
            if (f.selected > f.top_item) {
                f.selected -= 1;
            } else if (f.top_item > 0) {
                f.selected -= 1;
                f.top_item -= 1;

                printFeed(f.*, allocator);
            } else {
                // TODO same
                return;
            }
        },
        else => {
            return;
        },
    }

    moveCursor(f.*);
}
