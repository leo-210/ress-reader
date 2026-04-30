pub fn strLen(s: [*:0]const u8) u64 {
    var len: u64 = 0;
    while (s[len] != 0) {
        len += 1;
    }

    return len;
}
