///|
test "fnv1a64 standard test vectors" {
  // Known FNV-1a 64-bit reference values
  assert_eq(@hash.fnv1a64(b""), 0xcbf29ce484222325UL)
  assert_eq(@hash.fnv1a64(b"a"), 0xaf63dc4c8601ec8cUL)
  assert_eq(@hash.fnv1a64(b"foobar"), 0x85944171f73967e8UL)
}

///|
test "hash_bytes determinism and seed sensitivity" {
  let h0 = @hash.hash_bytes(b"moon-sketch", seed=0UL)
  let h0_again = @hash.hash_bytes(b"moon-sketch", seed=0UL)
  let h1 = @hash.hash_bytes(b"moon-sketch", seed=42UL)
  assert_eq(h0, h0_again)
  assert_true(h0 != h1)
  assert_true(@hash.hash_bytes(b"") != @hash.hash_bytes(b"\x00"))
}

///|
test "hash_string and hash_u64 consistency" {
  let s = "hello-moonbit"
  assert_eq(@hash.hash_string(s), @hash.hash_string(s))
  assert_true(@hash.hash_string(s, seed=1UL) != @hash.hash_string(s, seed=2UL))
  assert_eq(@hash.hash_u64(123456UL), @hash.hash_u64(123456UL))
  assert_true(@hash.hash_u64(0UL) != @hash.hash_u64(1UL))
}

///|
test "splitmix64 avalanche bit-flip quality" {
  let mut total_flipped = 0
  let trials = 64
  let base = @hash.splitmix64(0x123456789abcdef0UL)
  for bit = 0; bit < trials; bit = bit + 1 {
    let flipped = @hash.splitmix64(0x123456789abcdef0UL ^ (1UL << bit))
    total_flipped += (base ^ flipped).popcnt()
  }
  // Ideal average is 32 bits flipped per single-bit input change.
  let avg = total_flipped.to_double() / trials.to_double()
  assert_true(avg > 26.0 && avg < 38.0)
}

///|
test "hash_pair produces independent hashes with odd h2" {
  let (h1, h2) = @hash.hash_pair_string("endpoint:/api/v1/chat")
  assert_true(h1 != h2)
  assert_eq(h2 & 1UL, 1UL)
}

///|
test "little-endian codec round-trip" {
  let buf = @buffer.Buffer()
  @hash.write_header(buf, "MSK0", 1)
  @hash.write_u32_le(buf, 0xdeadbeefU)
  @hash.write_u64_le(buf, 0x0123456789abcdefUL)
  @hash.write_f64_le(buf, 3.141592653589793)
  let bytes = buf.to_bytes()
  let mut off = @hash.check_header(bytes, "MSK0", 1)
  assert_eq(@hash.read_u32_le(bytes, off), 0xdeadbeefU)
  off += 4
  assert_eq(@hash.read_u64_le(bytes, off), 0x0123456789abcdefUL)
  off += 8
  assert_eq(@hash.read_f64_le(bytes, off), 3.141592653589793)
}

///|
test "codec rejects invalid header and truncated data" {
  let buf = @buffer.Buffer()
  @hash.write_header(buf, "ABCD", 2)
  let bytes = buf.to_bytes()
  let bad_magic = try {
    ignore(@hash.check_header(bytes, "WXYZ", 2))
    false
  } catch {
    @hash.InvalidHeader(..) => true
    _ => false
  }
  assert_true(bad_magic)
  let bad_ver = try {
    ignore(@hash.check_header(bytes, "ABCD", 1))
    false
  } catch {
    @hash.UnsupportedVersion(..) => true
    _ => false
  }
  assert_true(bad_ver)
  let eof = try {
    ignore(@hash.read_u64_le(b"\x01\x02", 0))
    false
  } catch {
    @hash.UnexpectedEof(..) => true
    _ => false
  }
  assert_true(eof)
}

///|
test "offset addition cannot wrap past the end of a buffer" {
  let offset = 2147483647
  assert_true(
    try {
      ignore(@hash.read_u32_le(b"", offset))
      false
    } catch {
      @hash.UnexpectedEof(..) => true
      _ => false
    },
  )
  assert_true(
    try {
      ignore(@hash.read_u64_le(b"", offset))
      false
    } catch {
      @hash.UnexpectedEof(..) => true
      _ => false
    },
  )
  assert_true(
    try {
      ignore(@hash.read_f64_le(b"", offset))
      false
    } catch {
      @hash.UnexpectedEof(..) => true
      _ => false
    },
  )
}

///|
test "string hashing matches UTF-8 byte protocol for ASCII and Unicode" {
  for s in ["", "1", "user:123", "abc\u0000", "abcé", "月亮🌍"] {
    let data = @hash.encode_string(s)
    for seed in [0UL, 1UL, 0xffffffffffffffffUL] {
      assert_eq(@hash.hash_string(s, seed~), @hash.hash_bytes(data, seed~))
    }
    assert_eq(@hash.hash_pair_string(s), @hash.hash_pair(data))
  }
}

///|
test "ASCII carry propagation matches canonical bytes across lengths and row seeds" {
  let mut s = ""
  for i in 0..<256 {
    s += if i % 2 == 0 { "z" } else { "\u007f" }
    let b = @hash.encode_string(s)
    for
      seed in [
        0UL,
        0x6a09e667f3bcc908UL,
        0x243f6a8885a308d3UL + i.to_uint64(),
        0xffffffffffffffffUL,
      ] {
      assert_eq(@hash.hash_string(s, seed~), @hash.hash_bytes(b, seed~))
    }
  }
}

///|
test "word order and carries match the canonical UTF-8 hash" {
  for i in 0..<4096 {
    let seed = @hash.splitmix64(i.to_uint64())
    let text = (if i % 7 == 0 { "x月🌍" } else { "user:" }) +
      seed.to_string()
    let (lo, hi) = @hash.hash_string_words(text, seed~)
    assert_eq(
      (hi.to_uint64() << 32) | lo.to_uint64(),
      @hash.hash_bytes(@hash.encode_string(text), seed~),
    )
  }
}
