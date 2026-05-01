const std = @import("std");
const http = std.http;
const eql = std.mem.eql;

pub const Item = struct {
    title: []u8,
    desc: []u8,
    link: []u8,
};

pub fn parse(buff: []u8, items: []Item) !usize {
    const i = parseChunk(buff, items) catch |err| switch (err) {
        ParseError.ItemsOverflow => {
            return items.len;
        },
        else => {
            return err;
        },
    };

    return i;
}

pub const ParseError = error{
    UnclosedTag,
    UnclosedItem,
    UnexpectedToken,
    UnexpectedEOF,
    ItemsOverflow,
    NoCDATA,
};

fn parseChunk(buff: []u8, items: []Item) !usize {
    var i: usize = 0;

    var in_channel = false;
    var in_item = false;

    var current_item: usize = 0;

    while (i < buff.len) {
        if (buff[i] != '<') {
            i += 1;
            continue;
        }

        i += 1;

        if (i >= buff.len) {
            return ParseError.UnexpectedEOF;
        }

        var closing_tag = false;

        if (buff[i] == '/') {
            i += 1;
            closing_tag = true;
        }
        if (buff[i] == '?') {
            i += 1;
            while (i < buff.len and buff[i] != '?') {
                i += 1;
            }
            i += 1;
            if (i >= buff.len) {
                return ParseError.UnexpectedEOF;
            }
            if (buff[i] != '>') {
                return ParseError.UnexpectedToken;
            }
            continue;
        }

        const name = try parseTag(buff, &i);
        if (eql(u8, name, "channel")) {
            in_channel = !closing_tag;

            if (!in_channel) {
                break;
            }
        } else if (eql(u8, name, "item")) {
            in_item = !closing_tag;

            if (!in_item) {
                current_item += 1;
                if (current_item >= items.len) {
                    return ParseError.ItemsOverflow;
                }
            }
        } else if (in_item and !closing_tag and eql(u8, name, "title")) {
            items[current_item].title = try parseTextContent(buff, &i);
        } else if (in_item and !closing_tag and eql(u8, name, "description")) {
            items[current_item].desc = try parseTextContent(buff, &i);
        } else if (in_item and !closing_tag and eql(u8, name, "link")) {
            items[current_item].link = try parseTextContent(buff, &i);
        }

        i += 1;
    }

    if (in_item) {
        return ParseError.UnclosedItem;
    }

    return current_item;
}

fn parseTextContent(buff: []u8, i: *usize) ![]u8 {
    var cdata = false;
    var start = i.*;

    if (i.* + 9 < buff.len and eql(u8, buff[i.*..(i.* + 9)], "<![CDATA[")) {
        cdata = true;
        i.* += 9;
        start = i.*;
    }

    while (i.* < buff.len) {
        switch (buff[i.*]) {
            ']' => {
                if (cdata) {
                    i.* += 3;
                    if (i.* < buff.len and eql(u8, buff[(i.* - 3)..i.*], "]]>")) {
                        return buff[start..(i.* - 3)];
                    }

                    i.* -= 3;
                }
            },
            '<' => {
                if (!cdata) {
                    return buff[start..i.*];
                }
            },
            '&' => {
                // TODO
            },
            else => {},
        }

        i.* += 1;
    }

    return ParseError.UnexpectedEOF;
}

fn parseTag(buff: []u8, i: *usize) ![]u8 {
    const start = i.*;
    var parsing_name = true;
    var name_end: usize = start;

    while (i.* < buff.len) {
        if (!std.ascii.isAlphabetic(buff[i.*])) {
            if (parsing_name) {
                parsing_name = false;
                name_end = i.*;
            }

            if (buff[i.*] == '>') {
                i.* += 1;
                return buff[start..name_end];
            }
        }

        i.* += 1;
    }

    return ParseError.UnclosedTag;
}
