///|
let rrb_bits : Int32 = 5

///|
let rrb_branch : Int32 = 32

///|
let rrb_err_max : Int32 = 2

///|
priv enum RrbNode[T] {
  Leaf(Array[T])
  Branch(Array[RrbNode[T]], Array[Int32]?)
}

///|
fn[T] rrb_size(node : RrbNode[T]) -> Int32 {
  match node {
    Leaf(items) => items.length()
    Branch(children, sizes) =>
      match sizes {
        Some(s) => if s.is_empty() { 0 } else { s[s.length() - 1] }
        None => {
          let mut total = 0
          for c in children {
            total = total + rrb_size(c)
          }
          total
        }
      }
  }
}

///|
fn[T] make_branch(children : Array[RrbNode[T]], shift : Int32) -> RrbNode[T] {
  let full = 1 << shift
  let mut dense = true
  let n = children.length()
  let sizes : Array[Int32] = Array(capacity=n)
  let mut acc = 0
  for i in 0..<n {
    let sz = rrb_size(children[i])
    if i + 1 < n && sz != full {
      dense = false
    }
    acc = acc + sz
    sizes.push(acc)
  }
  Branch(children, if dense { None } else { Some(sizes) })
}

///|
fn[T] rrb_get(node : RrbNode[T], shift : Int32, index : Int32) -> T {
  match node {
    Leaf(items) => items[index]
    Branch(children, sizes) =>
      match sizes {
        None => {
          let slot = index >> shift
          let rem = index - (slot << shift)
          rrb_get(children[slot], shift - rrb_bits, rem)
        }
        Some(s) => {
          let mut slot = 0
          while slot + 1 < s.length() && index >= s[slot] {
            slot = slot + 1
          }
          let prev = if slot == 0 { 0 } else { s[slot - 1] }
          rrb_get(children[slot], shift - rrb_bits, index - prev)
        }
      }
  }
}

///|
fn[T] rrb_set(
  node : RrbNode[T],
  shift : Int32,
  index : Int32,
  value : T,
) -> RrbNode[T] {
  match node {
    Leaf(items) => Leaf(array_replace(items, index, value))
    Branch(children, sizes) =>
      match sizes {
        None => {
          let slot = index >> shift
          let rem = index - (slot << shift)
          let next = rrb_set(children[slot], shift - rrb_bits, rem, value)
          Branch(array_replace(children, slot, next), None)
        }
        Some(s) => {
          let mut slot = 0
          while slot + 1 < s.length() && index >= s[slot] {
            slot = slot + 1
          }
          let prev = if slot == 0 { 0 } else { s[slot - 1] }
          let next = rrb_set(
            children[slot],
            shift - rrb_bits,
            index - prev,
            value,
          )
          Branch(array_replace(children, slot, next), Some(s))
        }
      }
  }
}

///|
fn[T] rrb_push(
  node : RrbNode[T],
  shift : Int32,
  value : T,
) -> (RrbNode[T], RrbNode[T]?) {
  match node {
    Leaf(items) =>
      if items.length() < rrb_branch {
        let next = items.copy()
        next.push(value)
        (Leaf(next), None)
      } else {
        (node, Some(Leaf([value])))
      }
    Branch(children, _) => {
      let last = children.length() - 1
      let (updated, overflow) = rrb_push(
        children[last],
        shift - rrb_bits,
        value,
      )
      match overflow {
        None =>
          (make_branch(array_replace(children, last, updated), shift), None)
        Some(extra) => {
          let next_children = array_replace(children, last, updated)
          if next_children.length() < rrb_branch {
            next_children.push(extra)
            (make_branch(next_children, shift), None)
          } else {
            (
              make_branch(next_children, shift),
              Some(make_branch([extra], shift)),
            )
          }
        }
      }
    }
  }
}

///|
fn[T] rrb_pop(node : RrbNode[T], shift : Int32) -> (RrbNode[T]?, T) {
  match node {
    Leaf(items) => {
      let last = items[items.length() - 1]
      if items.length() == 1 {
        (None, last)
      } else {
        let next : Array[T] = Array(capacity=items.length() - 1)
        for i in 0..<(items.length() - 1) {
          next.push(items[i])
        }
        (Some(Leaf(next)), last)
      }
    }
    Branch(children, _) => {
      let last = children.length() - 1
      let (updated, popped) = rrb_pop(children[last], shift - rrb_bits)
      match updated {
        Some(child) =>
          (
            Some(make_branch(array_replace(children, last, child), shift)),
            popped,
          )
        None =>
          if children.length() == 1 {
            (None, popped)
          } else {
            let next : Array[RrbNode[T]] = Array(capacity=children.length() - 1)
            for i in 0..<(children.length() - 1) {
              next.push(children[i])
            }
            (Some(make_branch(next, shift)), popped)
          }
      }
    }
  }
}

///|
fn[T] rrb_take(node : RrbNode[T], shift : Int32, count : Int32) -> RrbNode[T] {
  match node {
    Leaf(items) => {
      let out : Array[T] = Array(capacity=count)
      for i in 0..<count {
        out.push(items[i])
      }
      Leaf(out)
    }
    Branch(children, _) => {
      let mut rem = count
      let out : Array[RrbNode[T]] = []
      for c in children {
        let sz = rrb_size(c)
        if rem <= sz {
          out.push(
            if rem == sz {
              c
            } else {
              rrb_take(c, shift - rrb_bits, rem)
            },
          )
          break
        }
        out.push(c)
        rem = rem - sz
      }
      make_branch(out, shift)
    }
  }
}

///|
fn[T] rrb_drop(node : RrbNode[T], shift : Int32, skip : Int32) -> RrbNode[T] {
  match node {
    Leaf(items) => {
      let out : Array[T] = Array(capacity=items.length() - skip)
      for i in skip..<items.length() {
        out.push(items[i])
      }
      Leaf(out)
    }
    Branch(children, _) => {
      let mut rem = skip
      let out : Array[RrbNode[T]] = []
      for c in children {
        let sz = rrb_size(c)
        if rem >= sz {
          rem = rem - sz
        } else if rem > 0 {
          out.push(rrb_drop(c, shift - rrb_bits, rem))
          rem = 0
        } else {
          out.push(c)
        }
      }
      make_branch(out, shift)
    }
  }
}

///|
fn[T] shrink_root(root : RrbNode[T], shift : Int32) -> (RrbNode[T], Int32) {
  let mut cur = root
  let mut sh = shift
  while sh > 0 {
    match cur {
      Branch(children, _) if children.length() == 1 => {
        cur = children[0]
        sh = sh - rrb_bits
      }
      _ => break
    }
  }
  (cur, sh)
}

///|
fn[T] rrb_visit(node : RrbNode[T], visit : (T) -> Bool) -> Bool {
  match node {
    Leaf(items) => {
      for x in items {
        if !visit(x) {
          return false
        }
      }
      true
    }
    Branch(children, _) => {
      for c in children {
        if !rrb_visit(c, visit) {
          return false
        }
      }
      true
    }
  }
}
