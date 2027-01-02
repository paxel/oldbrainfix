//! A text's change as `git diff` shows it (obf-1166): the lines removed
//! and added, a few unchanged ones around each change and the rest
//! folded, and in a changed line the words that changed.

/// A word of a changed line, and whether it is what changed in it.
pub type Word = (String, bool);

/// One line of a unified diff.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DiffLine {
    /// Unchanged, shown around a change.
    Same(String),
    /// In the text before, not after, by its words.
    Removed(Vec<Word>),
    /// In the text after, not before, by its words.
    Added(Vec<Word>),
    /// So many unchanged lines folded away.
    Fold(usize),
}

/// How many unchanged lines stand around each change.
pub const CONTEXT: usize = 3;

/// Above this many line pairs the two texts are not compared line by
/// line: every line of the one is removed, every line of the other
/// added, so a huge text never stalls a frame.
const MAX_CELLS: usize = 4_000_000;

/// The unified diff of `before` and `after`, `context` unchanged lines
/// around each change, the others folded.
pub fn unified(before: &str, after: &str, context: usize) -> Vec<DiffLine> {
    let old: Vec<&str> = before.split('\n').collect();
    let new: Vec<&str> = after.split('\n').collect();
    let ops = lines(&old, &new);
    // Which lines stand within `context` of a change.
    let changed: Vec<bool> = ops.iter().map(|op| !matches!(op, Op::Same(_))).collect();
    let near = |i: usize| {
        let from = i.saturating_sub(context);
        changed
            .iter()
            .skip(from)
            .take(
                i.saturating_add(context)
                    .saturating_add(1)
                    .saturating_sub(from),
            )
            .any(|c| *c)
    };
    let mut out = Vec::new();
    let mut folded = 0;
    let mut removed: Vec<&str> = Vec::new();
    let mut added: Vec<&str> = Vec::new();
    for (i, op) in ops.iter().enumerate() {
        match op {
            Op::Removed(line) => removed.push(line),
            Op::Added(line) => added.push(line),
            Op::Same(line) => {
                flush(&mut out, &mut removed, &mut added);
                if near(i) {
                    if folded > 0 {
                        out.push(DiffLine::Fold(folded));
                        folded = 0;
                    }
                    out.push(DiffLine::Same((*line).to_string()));
                } else {
                    folded = folded.saturating_add(1);
                }
            }
        }
        if !matches!(op, Op::Same(_)) && folded > 0 {
            out.push(DiffLine::Fold(folded));
            folded = 0;
        }
    }
    flush(&mut out, &mut removed, &mut added);
    if folded > 0 {
        out.push(DiffLine::Fold(folded));
    }
    out
}

/// One line of two texts side by side: what stands left and right of it,
/// by its words; none where that side has no such line.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Pair {
    pub left: Option<Vec<Word>>,
    pub right: Option<Vec<Word>>,
    /// Whether both sides say the same.
    pub same: bool,
}

/// `before` and `after` line by line beside each other (obf-1421), whole:
/// an unchanged line on both sides, a run of removed and added lines
/// paired in order by their words. `None` is a side with nothing at all.
pub fn paired(before: Option<&str>, after: Option<&str>) -> Vec<Pair> {
    let cut = |text: Option<&'_ str>| -> Vec<String> {
        text.map(|t| t.split('\n').map(str::to_string).collect())
            .unwrap_or_default()
    };
    let (old, new) = (cut(before), cut(after));
    let old: Vec<&str> = old.iter().map(String::as_str).collect();
    let new: Vec<&str> = new.iter().map(String::as_str).collect();
    let mut out = Vec::new();
    let mut removed: Vec<&str> = Vec::new();
    let mut added: Vec<&str> = Vec::new();
    for op in lines(&old, &new) {
        match op {
            Op::Removed(line) => removed.push(line),
            Op::Added(line) => added.push(line),
            Op::Same(line) => {
                beside(&mut out, &mut removed, &mut added);
                let words = Some(vec![(line.to_string(), false)]);
                out.push(Pair {
                    left: words.clone(),
                    right: words,
                    same: true,
                });
            }
        }
    }
    beside(&mut out, &mut removed, &mut added);
    out
}

/// A run of removed and added lines into `out`, paired in order.
fn beside(out: &mut Vec<Pair>, removed: &mut Vec<&str>, added: &mut Vec<&str>) {
    let whole = |line: &str| vec![(line.to_string(), false)];
    let mut olds = removed.iter();
    let mut news = added.iter();
    loop {
        let (left, right) = match (olds.next(), news.next()) {
            (Some(a), Some(b)) => {
                let (a, b) = words(a, b);
                (Some(a), Some(b))
            }
            (Some(a), None) => (Some(whole(a)), None),
            (None, Some(b)) => (None, Some(whole(b))),
            (None, None) => break,
        };
        out.push(Pair {
            left,
            right,
            same: false,
        });
    }
    removed.clear();
    added.clear();
}

/// A run of removed and added lines into `out`: the removed first, as
/// git shows them, each paired in order with an added one by its words.
fn flush(out: &mut Vec<DiffLine>, removed: &mut Vec<&str>, added: &mut Vec<&str>) {
    let mut marked_old = Vec::new();
    let mut marked_new = Vec::new();
    let mut olds = removed.iter();
    let mut news = added.iter();
    loop {
        match (olds.next(), news.next()) {
            (Some(a), Some(b)) => {
                let (x, y) = words(a, b);
                marked_old.push(x);
                marked_new.push(y);
            }
            (Some(a), None) => marked_old.push(vec![((*a).to_string(), false)]),
            (None, Some(b)) => marked_new.push(vec![((*b).to_string(), false)]),
            (None, None) => break,
        }
    }
    out.extend(marked_old.into_iter().map(DiffLine::Removed));
    out.extend(marked_new.into_iter().map(DiffLine::Added));
    removed.clear();
    added.clear();
}

enum Op<'a> {
    Same(&'a str),
    Removed(&'a str),
    Added(&'a str),
}

/// A step of walking two sequences by their longest common subsequence.
enum Step {
    Both,
    Left,
    Right,
}

/// The steps that walk `a` and `b` by their longest common subsequence,
/// the left one first where both would do.
fn walk<T: PartialEq>(a: &[T], b: &[T]) -> Vec<Step> {
    let table = lcs(a, b);
    let cell = |i: usize, j: usize| {
        table
            .get(i)
            .and_then(|row| row.get(j))
            .copied()
            .unwrap_or(0)
    };
    let (mut i, mut j) = (0, 0);
    let mut steps = Vec::new();
    loop {
        match (a.get(i), b.get(j)) {
            (Some(x), Some(y)) if x == y => {
                steps.push(Step::Both);
                i = i.saturating_add(1);
                j = j.saturating_add(1);
            }
            (Some(_), Some(_)) if cell(i.saturating_add(1), j) >= cell(i, j.saturating_add(1)) => {
                steps.push(Step::Left);
                i = i.saturating_add(1);
            }
            (Some(_), Some(_)) | (None, Some(_)) => {
                steps.push(Step::Right);
                j = j.saturating_add(1);
            }
            (Some(_), None) => {
                steps.push(Step::Left);
                i = i.saturating_add(1);
            }
            (None, None) => break,
        }
    }
    steps
}

/// The lines of `old` and `new` in order, by their longest common
/// subsequence.
fn lines<'a>(old: &[&'a str], new: &[&'a str]) -> Vec<Op<'a>> {
    if old.len().saturating_mul(new.len()) > MAX_CELLS {
        let mut ops: Vec<Op<'a>> = old.iter().map(|l| Op::Removed(l)).collect();
        ops.extend(new.iter().map(|l| Op::Added(l)));
        return ops;
    }
    let mut olds = old.iter();
    let mut news = new.iter();
    let mut ops = Vec::new();
    for step in walk(old, new) {
        match step {
            Step::Both => {
                let line = olds.next();
                news.next();
                ops.extend(line.map(|l| Op::Same(l)));
            }
            Step::Left => ops.extend(olds.next().map(|l| Op::Removed(l))),
            Step::Right => ops.extend(news.next().map(|l| Op::Added(l))),
        }
    }
    ops
}

/// The lengths of the longest common subsequences of the tails of `a`
/// and `b`.
fn lcs<T: PartialEq>(a: &[T], b: &[T]) -> Vec<Vec<usize>> {
    let mut table = vec![vec![0usize; b.len().saturating_add(1)]; a.len().saturating_add(1)];
    for (i, x) in a.iter().enumerate().rev() {
        let (now, below) = table.split_at_mut(i.saturating_add(1));
        let (Some(row), Some(next)) = (now.last_mut(), below.first()) else {
            continue;
        };
        for (j, y) in b.iter().enumerate().rev() {
            let diagonal = next.get(j.saturating_add(1)).copied().unwrap_or(0);
            let down = next.get(j).copied().unwrap_or(0);
            let right = row.get(j.saturating_add(1)).copied().unwrap_or(0);
            if let Some(cell) = row.get_mut(j) {
                *cell = if x == y {
                    diagonal.saturating_add(1)
                } else {
                    down.max(right)
                };
            }
        }
    }
    table
}

/// The words of `old` and `new`, spaces kept with them, each marked when
/// it is not in the other's longest common subsequence.
fn words(old: &str, new: &str) -> (Vec<Word>, Vec<Word>) {
    let a = tokens(old);
    let b = tokens(new);
    let mut left = Vec::new();
    let mut right = Vec::new();
    let mut lefts = a.iter();
    let mut rights = b.iter();
    for step in walk(&a, &b) {
        match step {
            Step::Both => {
                if let Some(token) = lefts.next() {
                    push(&mut left, token, false);
                }
                if let Some(token) = rights.next() {
                    push(&mut right, token, false);
                }
            }
            Step::Left => {
                if let Some(token) = lefts.next() {
                    push(&mut left, token, true);
                }
            }
            Step::Right => {
                if let Some(token) = rights.next() {
                    push(&mut right, token, true);
                }
            }
        }
    }
    (left, right)
}

/// `text` cut into words and the runs of spaces between them.
fn tokens(text: &str) -> Vec<&str> {
    let mut out = Vec::new();
    let mut rest = text;
    while let Some(first) = rest.chars().next() {
        let space = first.is_whitespace();
        let end = rest
            .char_indices()
            .find(|(_, c)| c.is_whitespace() != space)
            .map_or(rest.len(), |(at, _)| at);
        let (token, tail) = rest.split_at(end);
        out.push(token);
        rest = tail;
    }
    out
}

/// Adds `token` to `line`, joined to the last piece when both are marked
/// alike, so a line is a few pieces, not one per word.
fn push(line: &mut Vec<Word>, token: &str, changed: bool) {
    match line.last_mut() {
        Some((text, was)) if *was == changed => text.push_str(token),
        _ => line.push((token.to_string(), changed)),
    }
}

#[cfg(test)]
mod tests;
