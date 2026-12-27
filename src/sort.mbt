///|
/// 稳定排序与去重。
///
/// 排序用自底向上归并排序：比较次数 O(n log n)，相等的键**保持输入顺序**
///（不依赖 core 的 `Array::sort_by` 是否稳定），三个后端结果一致。

///|
priv struct SortEntry {
  key : NaturalKey
  value : String
}

///|
/// 稳定的自底向上归并排序（`c <= 0` 时取左半，保证稳定性）。
fn stable_sort_entries(entries : Array[SortEntry]) -> Array[SortEntry] {
  let n = entries.length()
  if n <= 1 {
    return entries
  }
  let mut src = entries
  let mut dst : Array[SortEntry] = []
  for i = 0; i < n; i = i + 1 {
    dst.push(src[i])
  }
  let mut width = 1
  while width < n {
    let mut left = 0
    while left < n {
      let mid = if left + width < n { left + width } else { n }
      let right = if left + 2 * width < n { left + 2 * width } else { n }
      let mut i = left
      let mut j = mid
      let mut k = left
      while i < mid && j < right {
        let c = src[i].key.compare(src[j].key)
        if c <= 0 {
          dst[k] = src[i]
          i = i + 1
        } else {
          dst[k] = src[j]
          j = j + 1
        }
        k = k + 1
      }
      while i < mid {
        dst[k] = src[i]
        i = i + 1
        k = k + 1
      }
      while j < right {
        dst[k] = src[j]
        j = j + 1
        k = k + 1
      }
      left = left + 2 * width
    }
    let tmp = src
    src = dst
    dst = tmp
    width = width * 2
  }
  src
}

///|
/// 返回一个新的已排序数组，不修改输入。排序稳定：比较为 0 的元素保持输入顺序。
pub fn sort(
  items : Array[String],
  options~ : Options = Options::default(),
) -> Array[String] {
  let entries : Array[SortEntry] = []
  for s in items {
    entries.push(SortEntry::{ key: NaturalKey::new(s, options~), value: s, })
  }
  let sorted = stable_sort_entries(entries)
  let out : Array[String] = []
  for e in sorted {
    out.push(e.value)
  }
  out
}

///|
/// 原地稳定排序：把 `items` 的内容替换成按选项排好序的内容。
pub fn sort_in_place(
  items : Array[String],
  options~ : Options = Options::default(),
) -> Unit {
  let sorted = sort(items, options~)
  let mut i = 0
  while i < sorted.length() {
    items[i] = sorted[i]
    i = i + 1
  }
}

///|
/// 排序后去重：比较为 0 的相邻元素只保留排序后最先出现的那一个（稳定）。
pub fn sort_unique(
  items : Array[String],
  options~ : Options = Options::default(),
) -> Array[String] {
  let sorted = sort(items, options~)
  let out : Array[String] = []
  let keys : Array[NaturalKey] = []
  for s in sorted {
    let k = NaturalKey::new(s, options~)
    if keys.length() == 0 || keys[keys.length() - 1].compare(k) != 0 {
      keys.push(k)
      out.push(s)
    }
  }
  out
}

///|
/// 判断数组是否已按给定选项非递减有序。
pub fn is_sorted(
  items : Array[String],
  options~ : Options = Options::default(),
) -> Bool {
  let n = items.length()
  let mut i = 1
  while i < n {
    if compare(items[i - 1], items[i], options~) > 0 {
      return false
    }
    i = i + 1
  }
  true
}
