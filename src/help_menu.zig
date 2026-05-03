const nc = @cImport({
    @cInclude("ncurses.h");
});

pub fn help(my: c_int, mx: c_int) void {
    const width = 47;
    const height = 10;

    const x = @divFloor(mx - width, 2);
    const y = @divFloor(my - height, 2);

    const help_win = nc.newwin(height, width, y, x);

    _ = nc.curs_set(0);
    _ = nc.box(help_win, 0, 0);

    _ = nc.mvwprintw(help_win, 1, 3, "q           quit program");
    _ = nc.mvwprintw(help_win, 2, 3, "h           open this help window");
    _ = nc.mvwprintw(help_win, 3, 3, "r           fetch feed articles");
    _ = nc.mvwprintw(help_win, 4, 3, "up/down     navigate current feed");
    _ = nc.mvwprintw(help_win, 5, 3, "left/right  navigate between feeds");
    _ = nc.mvwprintw(help_win, 6, 3, "a           add a new feed");
    _ = nc.mvwprintw(help_win, 7, 3, "R           remove current feed");
    _ = nc.mvwprintw(help_win, 8, 3, "enter       open selected article link");

    _ = nc.wrefresh(help_win);
    _ = nc.wgetch(help_win);

    _ = nc.delwin(help_win);
}
