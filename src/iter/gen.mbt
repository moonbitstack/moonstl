///|
async fn[T] async_suspend(cb : ((T) -> Unit) -> Unit) -> T noraise + nocancel = "%async.suspend"

///|
fn run_async(f : async () -> Unit noraise + nocancel) = "%async.run"

///|
async fn[X] capture_cancellation(
  f : async () -> X noraise,
  handler~ : async () -> X noraise + nocancel,
) -> X noraise + nocancel = "%async.capture_cancellation"

///|
/// Yield handle passed into `Gen::new` / `Gen::make` synchronous generators.
pub struct Yielder[T] {
  priv mut resume_cb : ((Unit) -> Unit)?
  priv mut next_val : T?
  priv mut finished : Bool
}

///|
/// Suspends the generator and emits `value` to the consumer.
pub async fn[T] Yielder::yield_(
  self : Yielder[T],
  value : T,
) -> Unit noraise + nocancel {
  self.next_val = Some(value)
  async_suspend(fn(resume_fn) { self.resume_cb = Some(resume_fn) })
}

///|
/// Zero-thread, 4-target synchronous generator backed by MoonBit's
/// `%async.suspend` / `%async.run` compiler intrinsics.
pub struct Gen[T] {
  priv state : Yielder[T]
  priv body : async (Yielder[T]) -> Unit
  priv mut started : Bool
}

///|
/// Creates a `Gen[T]` driven by `body`. Execution is lazy: nothing runs until
/// the first `next()` pull.
pub fn[T] Gen::new(body : async (Yielder[T]) -> Unit) -> Gen[T] {
  let state : Yielder[T] = { resume_cb: None, next_val: None, finished: false, }
  { state, body, started: false, }
}

///|
/// Pulls the next yielded element, or `None` once the generator finishes.
pub fn[T] Gen::next(self : Gen[T]) -> T? {
  if self.state.finished {
    return None
  }
  if !self.started {
    self.started = true
    let body = self.body
    let state = self.state
    run_async(async fn() noraise + nocancel {
      capture_cancellation(
        async fn() noraise { body(state) catch { _ => () } },
        handler=fn() { () },
      )
      state.finished = true
      state.resume_cb = None
    })
  } else {
    match self.state.resume_cb {
      Some(cb) => {
        self.state.resume_cb = None
        cb(())
      }
      None => {
        self.state.finished = true
        return None
      }
    }
  }
  let val = self.state.next_val
  self.state.next_val = None
  val
}

///|
/// Returns whether the generator has finished.
pub fn[T] Gen::is_done(self : Gen[T]) -> Bool {
  self.state.finished
}

///|
/// Views this generator as a lazy `Iter[T]`.
pub fn[T] Gen::iter(self : Gen[T]) -> Iter[T] {
  Iter::Iter(fn() { self.next() })
}

///|
/// Convenience constructor returning a lazy `Iter[T]` directly from a
/// `yield_`-driven generator body.
///
/// ```mbt check
/// test {
///   let fib = @iter.Gen::make(async fn(y) {
///     let mut a : Int32 = 0
///     let mut b : Int32 = 1
///     while true {
///       y.yield_(a)
///       let next = a + b
///       a = b
///       b = next
///     }
///   })
///   @test.assert_eq(fib.take(6).to_array(), [0, 1, 1, 2, 3, 5])
/// }
/// ```
pub fn[T] Gen::make(body : async (Yielder[T]) -> Unit) -> Iter[T] {
  Gen::new(body).iter()
}

///|
/// Step outcome of a bidirectional coroutine generator `Gen2`.
#derive(Eq, Debug)
pub(all) enum GenStep[Yield, Ret] {
  Yielded(Yield)
  Done(Ret)
}

///|
pub extend GenStep with Eq::{equal, not_equal}

///|
pub extend GenStep with Debug::{to_repr}

///|
/// Bidirectional yield handle for `Gen2`: `yield_(v)` emits `v` and suspends
/// until the caller resumes with `send(input)`, returning `input`.
pub struct Gen2Ctx[In, Yield] {
  priv mut resume_cb : ((In) -> Unit)?
  priv mut yielded : Yield?
}

///|
/// Emits `value` to the caller of `Gen2::send` and suspends until the next
/// `send(input)` supplies `In`.
pub async fn[In, Yield] Gen2Ctx::yield_(
  self : Gen2Ctx[In, Yield],
  value : Yield,
) -> In noraise + nocancel {
  self.yielded = Some(value)
  async_suspend(fn(resume_fn) { self.resume_cb = Some(resume_fn) })
}

///|
/// Bidirectional synchronous coroutine generator (`In` sent in on resume,
/// `Yield` emitted at each `yield_`, `Ret` returned on completion).
pub struct Gen2[In, Yield, Ret] {
  priv ctx : Gen2Ctx[In, Yield]
  priv body : async (Gen2Ctx[In, Yield], In) -> Ret noraise
  priv mut started : Bool
  priv mut finished : Bool
  priv mut final_ret : Ret?
}

///|
/// Creates a bidirectional generator `Gen2[In, Yield, Ret]`.
/// The first `send(first_in)` passes `first_in` as the second argument to
/// `body`; subsequent `send(next_in)` calls return `next_in` from `yield_`.
pub fn[In, Yield, Ret] Gen2::make(
  body : async (Gen2Ctx[In, Yield], In) -> Ret noraise,
) -> Gen2[In, Yield, Ret] {
  {
    ctx: { resume_cb: None, yielded: None, },
    body,
    started: false,
    finished: false,
    final_ret: None,
  }
}

///|
/// Advances the generator with `input`, returning `Yielded(y)` or `Done(ret)`.
/// Once `Done(ret)` is reached, further `send` calls return `Done(ret)`.
pub fn[In, Yield, Ret] Gen2::send(
  self : Gen2[In, Yield, Ret],
  input : In,
) -> GenStep[Yield, Ret] {
  if self.finished {
    return Done(self.final_ret.unwrap())
  }
  if !self.started {
    self.started = true
    let body = self.body
    let ctx = self.ctx
    run_async(async fn() noraise + nocancel {
      let mut out : Ret? = None
      capture_cancellation(
        async fn() noraise { out = Some(body(ctx, input)) },
        handler=fn() { () },
      )
      self.final_ret = out
      self.finished = true
      ctx.resume_cb = None
    })
  } else {
    match self.ctx.resume_cb {
      Some(cb) => {
        self.ctx.resume_cb = None
        cb(input)
      }
      None => {
        self.finished = true
        return Done(self.final_ret.unwrap())
      }
    }
  }
  match self.ctx.yielded {
    Some(y) => {
      self.ctx.yielded = None
      Yielded(y)
    }
    None => Done(self.final_ret.unwrap())
  }
}

///|
/// Whether the bidirectional generator has completed.
pub fn[In, Yield, Ret] Gen2::is_done(self : Gen2[In, Yield, Ret]) -> Bool {
  self.finished
}
