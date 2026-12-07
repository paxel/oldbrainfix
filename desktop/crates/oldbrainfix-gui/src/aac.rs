//! A sound of one's own as the phone keeps it (obf-1258, ADR 0086): AAC
//! in `.m4a`, mono at 44.1 kHz, about 64 kbit/s. Pure Rust, so the
//! desktop converts a picked file or its own recording without a
//! library of the system, as the phone converts with its own encoder.
//!
//! The encoder is the plainest AAC-LC there is (ISO/IEC 14496-3): long
//! blocks with the sine window only, one scalefactor for every band of a
//! frame, chosen as the finest that fits the frame's share of the bit
//! rate, and spectral codebook 11 for every band that is not silent. That
//! is enough for a voice saying "Pills!" or a short tune, and every AAC
//! decoder plays it. The file holds one track whose samples follow its
//! header (`moov` before `mdat`), so players start it at once.

/// The sample rate the encoder takes and writes.
pub const RATE: u32 = 44_100;

/// The samples of one frame.
const FRAME: usize = 1024;

/// The bits a frame may take: 64 kbit/s.
const FRAME_BITS: usize = 64_000 * FRAME / RATE as usize;

/// Where each scalefactor band of a long block starts, at 44.1 and
/// 48 kHz (Table 4.129), and where the last one ends.
const SWB_OFFSETS: [usize; 50] = [
    0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 48, 56, 64, 72, 80, 88, 96, 108, 120, 132, 144, 160,
    176, 196, 216, 240, 264, 292, 320, 352, 384, 416, 448, 480, 512, 544, 576, 608, 640, 672, 704,
    736, 768, 800, 832, 864, 896, 928, 1024,
];

/// The bands written: up to about 15 kHz, above which a voice or a tune
/// holds little at this bit rate.
const MAX_SFB: usize = 41;

/// Spectral codebook 11 (Table 4.A.12), indexed by `17 * y + z` of the
/// two magnitudes `y` and `z`, each at most 16, 16 meaning an escape:
/// the length of each codeword in bits.
#[rustfmt::skip]
static CB11_LENS: [u8; 289] = [
     4,  5,  6,  7,  8,  8,  9, 10, 10, 10, 11, 11, 12, 11, 12, 12,
    10,  5,  4,  5,  6,  7,  7,  8,  8,  9,  9,  9, 10, 10, 10, 10,
    11,  8,  6,  5,  5,  6,  7,  7,  8,  8,  8,  9,  9,  9, 10, 10,
    10, 10,  8,  7,  6,  6,  6,  7,  7,  8,  8,  8,  9,  9,  9, 10,
    10, 10, 10,  8,  8,  7,  7,  7,  7,  8,  8,  8,  8,  9,  9,  9,
    10, 10, 10, 10,  8,  8,  7,  7,  7,  7,  8,  8,  8,  9,  9,  9,
     9, 10, 10, 10, 10,  8,  9,  8,  8,  8,  8,  8,  8,  8,  9,  9,
     9, 10, 10, 10, 10, 10,  8,  9,  8,  8,  8,  8,  8,  8,  9,  9,
     9, 10, 10, 10, 10, 10, 10,  8, 10,  9,  8,  8,  9,  9,  9,  9,
     9, 10, 10, 10, 10, 10, 10, 11,  8, 10,  9,  9,  9,  9,  9,  9,
     9, 10, 10, 10, 10, 10, 10, 11, 11,  8, 11,  9,  9,  9,  9,  9,
     9, 10, 10, 10, 10, 10, 11, 10, 11, 11,  8, 11, 10,  9,  9, 10,
     9, 10, 10, 10, 10, 10, 11, 11, 11, 11, 11,  8, 11, 10, 10, 10,
    10, 10, 10, 10, 10, 10, 10, 11, 11, 11, 11, 11,  9, 11, 10,  9,
     9, 10, 10, 10, 10, 10, 10, 11, 11, 11, 11, 11, 11,  9, 11, 10,
    10, 10, 10, 10, 10, 10, 10, 10, 11, 11, 11, 11, 11, 11,  9, 12,
    10, 10, 10, 10, 10, 10, 10, 11, 11, 11, 11, 11, 11, 12, 12,  9,
     9,  8,  8,  8,  8,  8,  8,  8,  8,  8,  8,  8,  8,  8,  8,  9,
     5,
];

/// The codewords of [`CB11_LENS`].
#[rustfmt::skip]
static CB11_CODES: [u16; 289] = [
    0x000, 0x006, 0x019, 0x03d, 0x09c, 0x0c6, 0x1a7, 0x390,
    0x3c2, 0x3df, 0x7e6, 0x7f3, 0xffb, 0x7ec, 0xffa, 0xffe,
    0x38e, 0x005, 0x001, 0x008, 0x014, 0x037, 0x042, 0x092,
    0x0af, 0x191, 0x1a5, 0x1b5, 0x39e, 0x3c0, 0x3a2, 0x3cd,
    0x7d6, 0x0ae, 0x017, 0x007, 0x009, 0x018, 0x039, 0x040,
    0x08e, 0x0a3, 0x0b8, 0x199, 0x1ac, 0x1c1, 0x3b1, 0x396,
    0x3be, 0x3ca, 0x09d, 0x03c, 0x015, 0x016, 0x01a, 0x03b,
    0x044, 0x091, 0x0a5, 0x0be, 0x196, 0x1ae, 0x1b9, 0x3a1,
    0x391, 0x3a5, 0x3d5, 0x094, 0x09a, 0x036, 0x038, 0x03a,
    0x041, 0x08c, 0x09b, 0x0b0, 0x0c3, 0x19e, 0x1ab, 0x1bc,
    0x39f, 0x38f, 0x3a9, 0x3cf, 0x093, 0x0bf, 0x03e, 0x03f,
    0x043, 0x045, 0x09e, 0x0a7, 0x0b9, 0x194, 0x1a2, 0x1ba,
    0x1c3, 0x3a6, 0x3a7, 0x3bb, 0x3d4, 0x09f, 0x1a0, 0x08f,
    0x08d, 0x090, 0x098, 0x0a6, 0x0b6, 0x0c4, 0x19f, 0x1af,
    0x1bf, 0x399, 0x3bf, 0x3b4, 0x3c9, 0x3e7, 0x0a8, 0x1b6,
    0x0ab, 0x0a4, 0x0aa, 0x0b2, 0x0c2, 0x0c5, 0x198, 0x1a4,
    0x1b8, 0x38c, 0x3a4, 0x3c4, 0x3c6, 0x3dd, 0x3e8, 0x0ad,
    0x3af, 0x192, 0x0bd, 0x0bc, 0x18e, 0x197, 0x19a, 0x1a3,
    0x1b1, 0x38d, 0x398, 0x3b7, 0x3d3, 0x3d1, 0x3db, 0x7dd,
    0x0b4, 0x3de, 0x1a9, 0x19b, 0x19c, 0x1a1, 0x1aa, 0x1ad,
    0x1b3, 0x38b, 0x3b2, 0x3b8, 0x3ce, 0x3e1, 0x3e0, 0x7d2,
    0x7e5, 0x0b7, 0x7e3, 0x1bb, 0x1a8, 0x1a6, 0x1b0, 0x1b2,
    0x1b7, 0x39b, 0x39a, 0x3ba, 0x3b5, 0x3d6, 0x7d7, 0x3e4,
    0x7d8, 0x7ea, 0x0ba, 0x7e8, 0x3a0, 0x1bd, 0x1b4, 0x38a,
    0x1c4, 0x392, 0x3aa, 0x3b0, 0x3bc, 0x3d7, 0x7d4, 0x7dc,
    0x7db, 0x7d5, 0x7f0, 0x0c1, 0x7fb, 0x3c8, 0x3a3, 0x395,
    0x39d, 0x3ac, 0x3ae, 0x3c5, 0x3d8, 0x3e2, 0x3e6, 0x7e4,
    0x7e7, 0x7e0, 0x7e9, 0x7f7, 0x190, 0x7f2, 0x393, 0x1be,
    0x1c0, 0x394, 0x397, 0x3ad, 0x3c3, 0x3c1, 0x3d2, 0x7da,
    0x7d9, 0x7df, 0x7eb, 0x7f4, 0x7fa, 0x195, 0x7f8, 0x3bd,
    0x39c, 0x3ab, 0x3a8, 0x3b3, 0x3b9, 0x3d0, 0x3e3, 0x3e5,
    0x7e2, 0x7de, 0x7ed, 0x7f1, 0x7f9, 0x7fc, 0x193, 0xffd,
    0x3dc, 0x3b6, 0x3c7, 0x3cc, 0x3cb, 0x3d9, 0x3da, 0x7d3,
    0x7e1, 0x7ee, 0x7ef, 0x7f5, 0x7f6, 0xffc, 0xfff, 0x19d,
    0x1c2, 0x0b5, 0x0a1, 0x096, 0x097, 0x095, 0x099, 0x0a0,
    0x0a2, 0x0ac, 0x0a9, 0x0b1, 0x0b3, 0x0bb, 0x0c0, 0x18f,
    0x004,
];

/// The largest magnitude an escape carries.
const MAX_Q: u32 = 8191;

/// `samples` of one channel at [`RATE`], from -1 to 1, as an `.m4a`
/// file of AAC-LC. Its first frame is the encoder's start, as every AAC
/// file's is, so it lasts [`duration_ms`] of its length.
pub fn encode(samples: &[f32]) -> Vec<u8> {
    let frames = frame_count(samples.len());
    let window: Vec<f32> = (0..2 * FRAME)
        .map(|n| ((n as f64 + 0.5) * std::f64::consts::PI / (2 * FRAME) as f64).sin() as f32)
        .collect();
    let mdct = Mdct::new();
    // One frame of silence before the sound: each block covers the frame
    // before it too.
    let at = |i: usize| -> f32 {
        i.checked_sub(FRAME)
            .and_then(|i| samples.get(i))
            .map_or(0.0, |s| s.clamp(-1.0, 1.0) * 32768.0)
    };
    let mut blocks = Vec::with_capacity(frames);
    let mut block = vec![0f32; 2 * FRAME];
    for f in 0..frames {
        for (n, (slot, w)) in block.iter_mut().zip(&window).enumerate() {
            *slot = at(f.saturating_mul(FRAME).saturating_add(n)) * w;
        }
        blocks.push(frame(&mdct.transform(&block)));
    }
    mp4(&blocks, frames)
}

/// The frames a sound of `samples` takes: the start, then one for each
/// [`FRAME`] begun, and one more for the end of the last block.
pub fn frame_count(samples: usize) -> usize {
    samples.div_ceil(FRAME).saturating_add(1)
}

/// How long a file of `samples` lasts, start and end included, in
/// milliseconds: what a player of the file reads as its length.
pub fn duration_ms(samples: usize) -> u64 {
    (frame_count(samples).saturating_mul(FRAME) as u64)
        .saturating_mul(1000)
        .checked_div(u64::from(RATE))
        .unwrap_or_default()
}

/// The modified discrete cosine transform of a long block, by a complex
/// FFT of a quarter of its length.
struct Mdct {
    /// The twiddles before and after the FFT.
    pre: Vec<(f64, f64)>,
    post: Vec<(f64, f64)>,
}

impl Mdct {
    fn new() -> Mdct {
        let m = FRAME as f64;
        let turn = |a: f64| (a.cos(), -a.sin());
        Mdct {
            pre: (0..FRAME / 2)
                .map(|n| turn(std::f64::consts::PI * (n as f64 + 0.25) / m))
                .collect(),
            post: (0..FRAME / 2)
                .map(|k| turn(std::f64::consts::PI * k as f64 / m))
                .collect(),
        }
    }

    /// `X[k] = 2 Σ z[n] cos(π/M (n + 1/2 + M/2)(k + 1/2))` of the
    /// windowed block `z` of `2M` samples, as the standard scales it.
    fn transform(&self, z: &[f32]) -> Vec<f64> {
        let [a, b, c, d] = z.as_chunks::<{ FRAME / 2 }>().0 else {
            return vec![0.0; FRAME];
        };
        // Folded into a DCT-IV of M: (-c reversed - d, a - b reversed).
        let v: Vec<f64> = c
            .iter()
            .rev()
            .zip(d)
            .map(|(c, d)| -f64::from(*c) - f64::from(*d))
            .chain(
                a.iter()
                    .zip(b.iter().rev())
                    .map(|(a, b)| f64::from(*a) - f64::from(*b)),
            )
            .collect();
        let mut t: Vec<(f64, f64)> = v
            .iter()
            .step_by(2)
            .zip(v.iter().rev().step_by(2))
            .zip(&self.pre)
            .map(|((re, im), turn)| mul((*re, *im), *turn))
            .collect();
        fft(&mut t);
        let y: Vec<(f64, f64)> = t
            .iter()
            .zip(&self.post)
            .map(|(t, turn)| mul(*t, *turn))
            .collect();
        // X[2k] is the real part of y[k], X[M - 1 - 2k] minus its
        // imaginary part.
        y.iter()
            .zip(y.iter().rev())
            .flat_map(|(even, odd)| [2.0 * even.0, -2.0 * odd.1])
            .collect()
    }
}

fn mul(a: (f64, f64), b: (f64, f64)) -> (f64, f64) {
    (a.0 * b.0 - a.1 * b.1, a.0 * b.1 + a.1 * b.0)
}

/// An in-place radix-2 FFT, `X[k] = Σ x[n] e^(-2πi nk/L)`.
fn fft(x: &mut [(f64, f64)]) {
    let len = x.len();
    let mut j = 0;
    for i in 1..len {
        let mut bit = len >> 1;
        while j & bit != 0 {
            j ^= bit;
            bit >>= 1;
        }
        j |= bit;
        if i < j {
            x.swap(i, j);
        }
    }
    let mut size = 2;
    while size <= len {
        let angle = -2.0 * std::f64::consts::PI / size as f64;
        let step = (angle.cos(), angle.sin());
        for chunk in x.chunks_exact_mut(size) {
            let (low, high) = chunk.split_at_mut(size / 2);
            let mut w = (1.0, 0.0);
            for (a, b) in low.iter_mut().zip(high.iter_mut()) {
                let turned = mul(*b, w);
                let kept = *a;
                *a = (kept.0 + turned.0, kept.1 + turned.1);
                *b = (kept.0 - turned.0, kept.1 - turned.1);
                w = mul(w, step);
            }
        }
        size <<= 1;
    }
}

/// The coefficients of `spectrum` quantized at the scalefactor `gain`,
/// each at most [`MAX_Q`] in magnitude, and whether one had to be held
/// there.
fn quantize(spectrum: &[f64], gain: u8) -> (Vec<i32>, bool) {
    let step = 2f64.powf(-0.25 * (f64::from(gain) - 100.0));
    let mut held = false;
    let q = spectrum
        .iter()
        .take(SWB_OFFSETS[MAX_SFB])
        .map(|x| {
            let mut q = ((x.abs() * step).powf(0.75) + 0.4054).floor();
            if q > f64::from(MAX_Q) {
                held = true;
                q = f64::from(MAX_Q);
            }
            let q = q as i32;
            if *x < 0.0 { q.saturating_neg() } else { q }
        })
        .collect();
    (q, held)
}

/// The bits the spectral data of `q` takes: codebook 11 for each band
/// that holds anything, nothing for a silent one.
fn spectral_bits(q: &[i32]) -> usize {
    band_values(q)
        .into_iter()
        .filter(|values| heard(values))
        .flat_map(|values| values.as_chunks::<2>().0)
        .map(|[y, z]| {
            let (y, z) = (y.unsigned_abs(), z.unsigned_abs());
            usize::from(CB11_LENS.get(index(y, z)).copied().unwrap_or(0))
                .saturating_add(usize::from(y != 0))
                .saturating_add(usize::from(z != 0))
                .saturating_add(escape_bits(y))
                .saturating_add(escape_bits(z))
        })
        .sum()
}

/// The values of each band of `q`.
fn band_values(q: &[i32]) -> Vec<&[i32]> {
    SWB_OFFSETS
        .windows(2)
        .take(MAX_SFB)
        .map(|edges| match edges {
            [from, to] => q.get(*from..*to).unwrap_or_default(),
            _ => &[],
        })
        .collect()
}

/// Whether a band of `values` holds anything.
fn heard(values: &[i32]) -> bool {
    values.iter().any(|&v| v != 0)
}

fn index(y: u32, z: u32) -> usize {
    y.min(16).saturating_mul(17).saturating_add(z.min(16)) as usize
}

/// The bits of the escape of a magnitude `q`: none below 16, else `n - 4`
/// ones, a zero and `n` bits, `n` the place of its highest bit.
fn escape_bits(q: u32) -> usize {
    if q < 16 {
        return 0;
    }
    let n = 31_u32.saturating_sub(q.leading_zeros()) as usize;
    (2 * n).saturating_sub(3)
}

/// One frame of `spectrum`: the finest scalefactor whose frame fits
/// [`FRAME_BITS`].
fn frame(spectrum: &[f64]) -> Vec<u8> {
    let fits = |gain: u8| {
        let (q, held) = quantize(spectrum, gain);
        let bits = section_bits(&q)
            .saturating_add(56)
            .saturating_add(spectral_bits(&q));
        (!held && bits <= FRAME_BITS, q)
    };
    // The coarser the scalefactor, the fewer the bits: the finest one
    // that fits, between the finest of all and the coarsest.
    let (mut lo, mut hi) = (0u8, 255u8);
    while lo < hi {
        let mid = lo.saturating_add(hi.saturating_sub(lo) / 2);
        if fits(mid).0 {
            hi = mid;
        } else {
            lo = mid.saturating_add(1);
        }
    }
    let (_, q) = fits(hi);
    write_frame(&q, hi)
}

/// Whether each band of `q` holds anything.
fn bands(q: &[i32]) -> Vec<bool> {
    band_values(q).into_iter().map(heard).collect()
}

/// The runs of bands that are silent or not, as (silent, bands).
fn sections(q: &[i32]) -> Vec<(bool, usize)> {
    let mut out: Vec<(bool, usize)> = Vec::new();
    for heard in bands(q) {
        match out.last_mut() {
            Some((silent, len)) if *silent != heard => *len = (*len).saturating_add(1),
            _ => out.push((!heard, 1)),
        }
    }
    out
}

/// The bits of the section data and of the scalefactors of `q`.
fn section_bits(q: &[i32]) -> usize {
    let sections: usize = sections(q)
        .iter()
        .map(|&(_, len)| {
            (len / 31)
                .saturating_add(1)
                .saturating_mul(5)
                .saturating_add(4)
        })
        .sum();
    let heard = bands(q).iter().filter(|&&h| h).count();
    // Each scalefactor the same as the one before: a one-bit codeword.
    sections.saturating_add(heard)
}

/// A raw data block of one channel: its single channel element and the
/// end.
fn write_frame(q: &[i32], gain: u8) -> Vec<u8> {
    let mut out = Bits::default();
    out.put(0, 3); // a single channel element
    out.put(0, 4); // its tag
    out.put(u32::from(gain), 8); // global gain
    out.put(0, 1); // reserved
    out.put(0, 2); // only long blocks
    out.put(0, 1); // the sine window
    out.put(MAX_SFB as u32, 6);
    out.put(0, 1); // no prediction
    let sections = sections(q);
    for &(silent, len) in &sections {
        out.put(if silent { 0 } else { 11 }, 4);
        let mut left = len;
        while left >= 31 {
            out.put(31, 5);
            left = left.saturating_sub(31);
        }
        out.put(left as u32, 5);
    }
    for heard in bands(q) {
        if heard {
            out.put(0, 1); // the scalefactor of the band before
        }
    }
    out.put(0, 1); // no pulses
    out.put(0, 1); // no temporal noise shaping
    out.put(0, 1); // no gain control
    for values in band_values(q).into_iter().filter(|values| heard(values)) {
        for [y, z] in values.as_chunks::<2>().0 {
            put_pair(&mut out, *y, *z);
        }
    }
    out.put(7, 3); // the end
    out.bytes()
}

/// Two coefficients: the codeword of their magnitudes, the sign of each
/// that is not zero, one for minus, and the escape of each from 16 on.
fn put_pair(out: &mut Bits, y: i32, z: i32) {
    let at = index(y.unsigned_abs(), z.unsigned_abs());
    let code = CB11_CODES.get(at).copied().unwrap_or(0);
    out.put(
        u32::from(code),
        u32::from(CB11_LENS.get(at).copied().unwrap_or(0)),
    );
    for v in [y, z] {
        if v != 0 {
            out.put(u32::from(v < 0), 1);
        }
    }
    put_escape(out, y.unsigned_abs());
    put_escape(out, z.unsigned_abs());
}

fn put_escape(out: &mut Bits, q: u32) {
    if q < 16 {
        return;
    }
    let n = 31_u32.saturating_sub(q.leading_zeros());
    for _ in 4..n {
        out.put(1, 1);
    }
    out.put(0, 1);
    out.put(q.saturating_sub(1 << n), n);
}

/// Bits written from the highest down.
#[derive(Default)]
struct Bits {
    out: Vec<u8>,
    held: u64,
    count: u32,
}

impl Bits {
    fn put(&mut self, value: u32, bits: u32) {
        for i in (0..bits).rev() {
            self.held = (self.held << 1) | u64::from((value >> i) & 1);
            self.count = self.count.saturating_add(1);
            if self.count == 8 {
                self.out.push(self.held as u8);
                self.held = 0;
                self.count = 0;
            }
        }
    }

    fn bytes(mut self) -> Vec<u8> {
        if self.count > 0 {
            self.out
                .push((self.held << 8_u32.saturating_sub(self.count)) as u8);
        }
        self.out
    }
}

/// The frames as an `.m4a` file: one AAC track, its header before its
/// samples.
fn mp4(frames: &[Vec<u8>], count: usize) -> Vec<u8> {
    let samples = count.saturating_mul(FRAME) as u32;
    let ftyp = boxed(
        b"ftyp",
        &[b"M4A ".as_slice(), &[0; 4], b"M4A mp42isom"].concat(),
    );
    // The header with the samples' place still open, to learn its size.
    let header = |at: u32| [ftyp.clone(), moov(frames, samples, at)].concat();
    let size = header(0).len() as u32;
    let mut out = header(size.saturating_add(8));
    let data: usize = frames.iter().map(Vec::len).sum();
    out.extend_from_slice(&(data.saturating_add(8) as u32).to_be_bytes());
    out.extend_from_slice(b"mdat");
    for f in frames {
        out.extend_from_slice(f);
    }
    out
}

/// A box of `kind` around `body`.
fn boxed(kind: &[u8; 4], body: &[u8]) -> Vec<u8> {
    let mut out = (body.len().saturating_add(8) as u32).to_be_bytes().to_vec();
    out.extend_from_slice(kind);
    out.extend_from_slice(body);
    out
}

/// A full box, version 0 with `flags`.
fn full(kind: &[u8; 4], flags: u32, body: &[u8]) -> Vec<u8> {
    boxed(kind, &[flags.to_be_bytes().as_slice(), body].concat())
}

/// The unity matrix of a movie and a track header.
fn matrix() -> Vec<u8> {
    [0x0001_0000u32, 0, 0, 0, 0x0001_0000, 0, 0, 0, 0x4000_0000]
        .iter()
        .flat_map(|v| v.to_be_bytes())
        .collect()
}

fn be32(values: &[u32]) -> Vec<u8> {
    values.iter().flat_map(|v| v.to_be_bytes()).collect()
}

/// The movie of one track of `frames`, lasting `samples`, whose samples
/// start at `at` in the file.
fn moov(frames: &[Vec<u8>], samples: u32, at: u32) -> Vec<u8> {
    let mvhd = full(
        b"mvhd",
        0,
        &[
            be32(&[0, 0, RATE, samples, 0x0001_0000]),
            vec![0x01, 0x00, 0, 0],
            vec![0; 8],
            matrix(),
            vec![0; 24],
            be32(&[2]),
        ]
        .concat(),
    );
    let tkhd = full(
        b"tkhd",
        3,
        &[
            be32(&[0, 0, 1, 0, samples, 0, 0]),
            vec![0, 0, 0, 0, 0x01, 0x00, 0, 0],
            matrix(),
            be32(&[0, 0]),
        ]
        .concat(),
    );
    // "und", no language named.
    let mdhd = full(
        b"mdhd",
        0,
        &[be32(&[0, 0, RATE, samples]), vec![0x55, 0xc4, 0, 0]].concat(),
    );
    let hdlr = full(
        b"hdlr",
        0,
        &[
            be32(&[0]),
            b"soun".to_vec(),
            vec![0; 12],
            b"SoundHandler\0".to_vec(),
        ]
        .concat(),
    );
    let smhd = full(b"smhd", 0, &[0; 4]);
    let dinf = boxed(
        b"dinf",
        &full(b"dref", 0, &[be32(&[1]), full(b"url ", 1, &[])].concat()),
    );
    let bitrate = 64_000u32;
    let esds = full(
        b"esds",
        0,
        &[
            vec![0x03, 25, 0x00, 0x01, 0x00],
            vec![0x04, 17, 0x40, 0x15, 0x00, 0x18, 0x00],
            be32(&[bitrate, bitrate]),
            // AAC-LC, 44.1 kHz, one channel.
            vec![0x05, 2, 0x12, 0x08],
            vec![0x06, 1, 0x02],
        ]
        .concat(),
    );
    let mp4a = boxed(
        b"mp4a",
        &[
            vec![0; 6],
            vec![0, 1],
            vec![0; 8],
            vec![0, 1, 0, 16, 0, 0, 0, 0],
            be32(&[RATE << 16]),
            esds,
        ]
        .concat(),
    );
    let count = frames.len() as u32;
    let stsd = full(b"stsd", 0, &[be32(&[1]), mp4a].concat());
    let stts = full(b"stts", 0, &be32(&[1, count, FRAME as u32]));
    let stsc = full(b"stsc", 0, &be32(&[1, 1, count, 1]));
    let sizes: Vec<u32> = frames.iter().map(|f| f.len() as u32).collect();
    let stsz = full(b"stsz", 0, &[be32(&[0, count]), be32(&sizes)].concat());
    let stco = full(b"stco", 0, &be32(&[1, at]));
    let stbl = boxed(b"stbl", &[stsd, stts, stsc, stsz, stco].concat());
    let minf = boxed(b"minf", &[smhd, dinf, stbl].concat());
    let mdia = boxed(b"mdia", &[mdhd, hdlr, minf].concat());
    let trak = boxed(b"trak", &[tkhd, mdia].concat());
    boxed(b"moov", &[mvhd, trak].concat())
}

#[cfg(test)]
mod tests;
