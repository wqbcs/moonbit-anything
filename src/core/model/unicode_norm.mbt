///|
/// W227 / CS-214 / VR-24：Unicode 规范化（NFC）纯函数实现（Unicode 15.1.0）。
/// 数据表见 `unicode_norm_data.mbt`（生成自 UCD 15.1.0：UnicodeData.txt +
/// CompositionExclusions.txt；来源登记见 docs/00-research/sources.md S-52）。
/// 仅在录制/观测 header 的 `nondeterministic` 声明 `unicode-normalization` 时启用；
/// 默认比较仍按码点序列严格比较（不做 NFC/NFD 归一化）。

///|
fn unicode_binary_search(keys : Array[Int32], value : Int32) -> Int32? {
  let mut lo = 0
  let mut hi = keys.length() - 1
  while lo <= hi {
    let mid = (lo + hi) / 2
    let key = keys[mid]
    if key == value {
      return Some(mid)
    } else if key < value {
      lo = mid + 1
    } else {
      hi = mid - 1
    }
  }
  None
}

///|
fn unicode_ccc_of(cp : Int32) -> Int32 {
  match unicode_binary_search(unicode_ccc_keys, cp) {
    Some(index) => unicode_ccc_values[index]
    None => 0
  }
}

///|
fn unicode_decompose_cp(cp : Int32, out : Array[Int32]) -> Unit {
  // Hangul 音节算法分解：SBase U+AC00，LBase U+1100，VBase U+1161，TBase U+11A7
  if cp >= 0xAC00 && cp <= 0xD7A3 {
    let s_index = cp - 0xAC00
    let l = 0x1100 + s_index / 588
    let v = 0x1161 + s_index % 588 / 28
    let t = 0x11A7 + s_index % 28
    out.push(l)
    out.push(v)
    if t != 0x11A7 {
      out.push(t)
    }
    return
  }
  match unicode_binary_search(unicode_decomp_keys, cp) {
    Some(index) => {
      let mut i = unicode_decomp_offsets[index]
      let end = unicode_decomp_offsets[index + 1]
      while i < end {
        unicode_decompose_cp(unicode_decomp_values[i], out)
        i = i + 1
      }
    }
    None => out.push(cp)
  }
}

///|
fn unicode_canonical_order(cps : Array[Int32]) -> Unit {
  let mut i = 1
  while i < cps.length() {
    let c = unicode_ccc_of(cps[i])
    if c != 0 {
      let mut j = i
      while j > 0 {
        let prev = unicode_ccc_of(cps[j - 1])
        if prev == 0 || prev <= c {
          break
        }
        let tmp = cps[j - 1]
        cps[j - 1] = cps[j]
        cps[j] = tmp
        j = j - 1
      }
    }
    i = i + 1
  }
}

///|
fn unicode_compose_pair(a : Int32, b : Int32) -> Int32? {
  // Hangul 算法组合：L+V → LV；LV+T → LVT
  if a >= 0x1100 && a <= 0x1112 && b >= 0x1161 && b <= 0x1175 {
    let l = a - 0x1100
    let v = b - 0x1161
    return Some(0xAC00 + l * 588 + v * 28)
  }
  if a >= 0xAC00 &&
    a <= 0xD7A3 &&
    (a - 0xAC00) % 28 == 0 &&
    b >= 0x11A8 &&
    b <= 0x11C2 {
    return Some(a + (b - 0x11A7))
  }
  let key : Int64 = (a.to_int64() << 32) | b.to_int64()
  let mut lo = 0
  let mut hi = unicode_comp_keys.length() - 1
  while lo <= hi {
    let mid = (lo + hi) / 2
    let k = unicode_comp_keys[mid]
    if k == key {
      return Some(unicode_comp_values[mid])
    } else if k < key {
      lo = mid + 1
    } else {
      hi = mid - 1
    }
  }
  None
}

///|
fn unicode_compose(cps : Array[Int32]) -> Array[Int32] {
  let out : Array[Int32] = []
  let mut starter_index = -1
  let mut last_ccc = 0
  for cp in cps {
    let c = unicode_ccc_of(cp)
    let mut composed = false
    if starter_index >= 0 && (last_ccc == 0 || last_ccc < c) {
      match unicode_compose_pair(out[starter_index], cp) {
        Some(composite) => {
          out[starter_index] = composite
          composed = true
        }
        None => ()
      }
    }
    if composed {
      continue
    }
    if c == 0 {
      starter_index = out.length()
      last_ccc = 0
    } else {
      last_ccc = c
    }
    out.push(cp)
  }
  out
}

///|
/// W227 / CS-214 / VR-24：将字符串规范化为 Unicode NFC。
/// ASCII 快速路径直接返回；否则 Canonical Decomposition → Canonical Ordering → Canonical Composition。
pub fn unicode_nfc(input : String) -> String {
  let chars = input.to_array()
  let mut ascii = true
  for ch in chars {
    if ch.to_int() >= 0x80 {
      ascii = false
      break
    }
  }
  if ascii {
    return input
  }
  let decomposed : Array[Int32] = []
  for ch in chars {
    unicode_decompose_cp(ch.to_int(), decomposed)
  }
  unicode_canonical_order(decomposed)
  let composed = unicode_compose(decomposed)
  let out : Array[Char] = []
  for cp in composed {
    match cp.to_char() {
      Some(ch) => out.push(ch)
      None => ()
    }
  }
  String::from_array(out)
}
