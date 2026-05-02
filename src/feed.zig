const nc = @cImport({
    @cInclude("ncurses.h");
});

const std = @import("std");

const util = @import("./util.zig");
const parser = @import("./xml/parser.zig");
const col = @import("./colors.zig");

const offset = 3;

pub const Item = struct {
    title: [*:0]const u8,
    desc: [*:0]const u8,
    link: [*:0]const u8,
    y: c_int = 0,
};

pub const Feed = struct {
    win: ?*nc.WINDOW,

    link: []const u8,

    fetched: bool = false,
    loading: bool = false,

    width: c_int,
    height: c_int,

    items: []Item,
    n_items: usize = 0,

    selected: usize = 0,
    top_item: usize = 0,
    bottom_item: usize = 0,
};

const FetchError = error{WrongStatusCode};

fn fetch(link: []const u8, buff: []u8, allocator: std.mem.Allocator) !usize {
    const url = try std.Uri.parse(link);

    var client = std.http.Client{ .allocator = allocator };
    defer client.deinit();

    var hbuffer: [1024]u8 = undefined;
    const options = std.http.Client.RequestOptions{ .server_header_buffer = &hbuffer };

    var req = try client.open(std.http.Method.GET, url, options);
    defer req.deinit();
    _ = try req.send();
    _ = try req.finish();
    _ = try req.wait();

    if (req.response.status != std.http.Status.ok) {
        return FetchError.WrongStatusCode;
    }

    return req.read(buff);
}

const buff_size = 1 << 14;

pub fn fetchFeed(f: *Feed, allocator: std.mem.Allocator) !void {
    const buff = allocator.alloc(u8, buff_size) catch @panic("out of memory");
    defer allocator.free(buff);

    const i = try fetch(f.link, buff, allocator);

    const items: []parser.Item = allocator.alloc(parser.Item, f.items.len) catch @panic("out of memory");
    defer allocator.free(items);
    const j = try parser.parse(buff[0..i], items);

    f.n_items = j;

    for (0..j) |k| {
        f.items[k].y = 0;
        f.items[k].title = allocator.dupeZ(u8, items[k].title) catch @panic("out of memory");
        f.items[k].desc = allocator.dupeZ(u8, items[k].desc) catch @panic("out of memory");
        f.items[k].link = allocator.dupeZ(u8, items[k].link) catch @panic("out of memory");
    }

    f.fetched = true;
    f.loading = false;

    f.top_item = 0;
    f.selected = 0;
}

pub fn initFeed(f: *Feed, link: []const u8, height: c_int, width: c_int, y: c_int, x: c_int) void {
    const win = nc.newwin(height, width, y, x);

    _ = nc.keypad(win, true);
    _ = nc.box(win, 0, 0);

    f.win = win;

    f.width = width - 2;
    f.height = height - 2;

    f.link = link;

    f.fetched = false;
    f.loading = false;

    f.n_items = 0;

    f.top_item = 0;
    f.bottom_item = 0;
    f.selected = 0;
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

fn printItem(item: Item, feed: *Feed, allocator: std.mem.Allocator) c_int {
    const y = item.y - feed.items[feed.top_item].y + 1;

    _ = nc.mvwprintw(feed.win, y, 1, "   ");

    var lines: c_int = 0;

    const title_len = util.strLen(item.title);
    const desc_len = util.strLen(item.desc);

    const wrapped_title = wrapText(item.title, feed.width - offset, allocator);
    // TODO vraiment bien free le truc
    defer allocator.free(std.mem.span(wrapped_title));

    const wrapped_desc = wrapText(item.desc, feed.width - offset, allocator);
    defer allocator.free(std.mem.span(wrapped_desc));

    _ = nc.wattron(feed.win, nc.A_BOLD);
    lines += printWrappedText(wrapped_title, title_len, offset + 1, y, feed.win) + 1;
    _ = nc.wattroff(feed.win, nc.A_BOLD);
    lines += printWrappedText(wrapped_desc, desc_len, offset + 1, y + lines, feed.win);

    _ = nc.wattron(feed.win, nc.COLOR_PAIR(col.link));
    _ = nc.mvwprintw(feed.win, y + lines, offset + 1, item.link);
    _ = nc.wattroff(feed.win, nc.COLOR_PAIR(col.link));

    return lines + 1;
}

pub fn wipeFeed(feed: *Feed) void {
    _ = nc.werase(feed.win);
    _ = nc.box(feed.win, 0, 0);
    _ = nc.wrefresh(feed.win);
}

pub fn printFeed(feed: *Feed, allocator: std.mem.Allocator) void {
    _ = nc.werase(feed.win);

    if (!feed.fetched) {
        _ = nc.curs_set(0);

        const not_loadind_text = "Press r to fetch articles.";
        const loading_text = "Loading feed...";

        var text: [*:0]const u8 = undefined;
        var l: c_int = 0;

        if (feed.loading) {
            text = allocator.dupeZ(u8, loading_text) catch @panic("out of memory");
            l = @intCast(loading_text.len);
        } else {
            text = allocator.dupeZ(u8, not_loadind_text) catch @panic("out of memory");
            l = @intCast(not_loadind_text.len);
        }
        defer allocator.free(std.mem.span(text));

        _ = nc.mvwprintw(feed.win, @divFloor(feed.height, 2), @divFloor(feed.width - l, 2), text);
        _ = nc.box(feed.win, 0, 0);
        _ = nc.wrefresh(feed.win);

        return;
    }

    _ = nc.curs_set(1);

    const top_y = feed.items[feed.top_item].y;

    var lines: c_int = 0;

    for (feed.top_item..feed.n_items) |i| {
        feed.items[i].y = top_y + lines;

        if (lines > feed.height) {
            feed.bottom_item = i - 1;

            _ = nc.box(feed.win, 0, 0);
            _ = nc.wrefresh(feed.win);
            return;
        }

        lines += printItem(feed.items[i], feed, allocator) + 1;
    }
    feed.bottom_item = feed.n_items - 1;

    _ = nc.box(feed.win, 0, 0);
    _ = nc.wrefresh(feed.win);
}

pub fn moveCursor(feed: *Feed) void {
    const x = 2;
    const y = feed.items[feed.selected].y - feed.items[feed.top_item].y + 1;

    _ = nc.wmove(feed.win, y, x);
}

pub fn loop(f: *Feed, c: c_int, allocator: std.mem.Allocator) void {
    switch (c) {
        nc.KEY_DOWN => {
            if (f.selected < f.bottom_item - 1) {
                f.selected += 1;
            } else if (f.selected < f.items.len - 1) {
                f.selected += 1;
                f.top_item += 1;

                printFeed(f, allocator);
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

                printFeed(f, allocator);
            } else {
                // TODO same
                return;
            }
        },
        'r' => {
            f.fetched = false;
            f.loading = true;

            printFeed(f, allocator);

            fetchFeed(f, allocator) catch {
                //TODO
            };

            printFeed(f, allocator);
        },
        else => {
            return;
        },
    }

    moveCursor(f);
}
