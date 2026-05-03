const std = @import("std");

const nc = @cImport({
    @cInclude("ncurses.h");
});

const feed = @import("./feed.zig");
const col = @import("./colors.zig");
const help_menu = @import("./help_menu.zig");

const version = "0.1.0";

fn footer(mx: c_int, my: c_int) void {
    const win = nc.newwin(1, mx, my - 1, 0);
    _ = nc.mvwprintw(win, 0, 0, " RSS-reader v0.1.0 by Leo-21.");
    _ = nc.wrefresh(win);
}

pub fn main() !void {
    const allocator = std.heap.c_allocator;

    _ = nc.initscr();
    _ = nc.noecho();
    _ = nc.cbreak();
    _ = nc.curs_set(1);

    _ = nc.start_color();
    _ = nc.use_default_colors();

    _ = nc.init_pair(col.link, nc.COLOR_BLUE, -1);

    const mx = nc.getmaxx(nc.stdscr);
    const my = nc.getmaxy(nc.stdscr);

    footer(mx, my);

    const link = "https://feeds.bbci.co.uk/news/world/rss.xml";

    var f: feed.Feed = undefined;
    feed.initFeed(&f, link, my - 2, mx, 1, 0);

    const items = allocator.alloc(feed.Item, 15) catch @panic("out of memory");
    defer allocator.free(items);
    f.items = items;

    feed.printFeed(&f, allocator);
    feed.moveCursor(&f);

    var c: c_int = 0;
    while (c != 'q') {
        c = nc.wgetch(f.win);

        switch (c) {
            'h' => {
                help_menu.help(my, mx);
                feed.printFeed(&f, allocator);
                feed.moveCursor(&f);
            },
            else => {},
        }

        feed.loop(&f, c, allocator);
    }

    _ = nc.endwin();
}
