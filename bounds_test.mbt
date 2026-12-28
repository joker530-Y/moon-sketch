///|
test "CMS rejects wrapped table and snapshot sizes" {
  assert_true(
    try {
      ignore(@cms.CountMinSketch::new(65536, 65536))
      false
    } catch {
      @cms.InvalidParameter(_) => true
      _ => false
    },
  )
}

///|
test "Cuckoo rejects capacities that overflow bucket rounding" {
  assert_true(
    try {
      ignore(@cuckoo.CuckooFilter::new(2147483647))
      false
    } catch {
      @cuckoo.InvalidParameter(_) => true
      _ => false
    },
  )
}

///|
test "Bloom rejects NaN" {
  assert_true(
    try {
      ignore(@bloom.BloomFilter::new(100, 0.0 / 0.0))
      false
    } catch {
      @bloom.InvalidParameter(_) => true
      _ => false
    },
  )
}

///|
test "CMS rejects NaN error parameters" {
  for pair in [(0.0 / 0.0, 0.1), (0.1, 0.0 / 0.0)] {
    let (e, d) = pair
    assert_true(
      try {
        ignore(@cms.CountMinSketch::with_error_bounds(e, d))
        false
      } catch {
        @cms.InvalidParameter(_) => true
        _ => false
      },
    )
  }
}

///|
test "computed sizes must fit before conversion and allocation" {
  assert_true(
    try {
      ignore(@bloom.BloomFilter::new(1000000000, 0.01))
      false
    } catch {
      @bloom.InvalidParameter(_) => true
      _ => false
    },
  )
  assert_true(
    try {
      ignore(@cms.CountMinSketch::with_error_bounds(1.0e-30, 0.01))
      false
    } catch {
      @cms.InvalidParameter(_) => true
      _ => false
    },
  )
  assert_true(
    try {
      ignore(@cms.CountMinSketch::new(268435456, 1))
      false
    } catch {
      @cms.InvalidParameter(_) => true
      _ => false
    },
  )
  assert_true(
    try {
      ignore(@cuckoo.CuckooFilter::new(536870913))
      false
    } catch {
      @cuckoo.InvalidParameter(_) => true
      _ => false
    },
  )
}
