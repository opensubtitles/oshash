// OpenSubtitles Hash (OSHash) v2.0.0 - Rust implementation.
use std::env;
use std::fs::{self, File};
use std::io::{Error, ErrorKind, Read, Seek, SeekFrom};

const HASH_BLK_SIZE: u64 = 65536;

/// Sum the 64KB chunk at `offset` as little-endian u64 words (wrapping).
fn sum_chunk(file: &mut File, offset: u64) -> Result<u64, Error> {
    let mut buf = [0u8; HASH_BLK_SIZE as usize];
    file.seek(SeekFrom::Start(offset))?;
    file.read_exact(&mut buf)?; // fails on a short read

    // One 8-byte pattern repeated: all zeros, all FF, or another fill
    if buf[8..] == buf[..buf.len() - 8] {
        return Err(Error::new(
            ErrorKind::InvalidData,
            "Placeholder file: first or last 64 KB is one repeated pattern",
        ));
    }

    Ok(buf.chunks_exact(8).fold(0u64, |sum, word| {
        sum.wrapping_add(u64::from_le_bytes(word.try_into().unwrap()))
    }))
}

fn compute_hash(mut file: File, fsize: u64) -> Result<String, Error> {
    let hash_val = fsize
        .wrapping_add(sum_chunk(&mut file, 0)?)
        .wrapping_add(sum_chunk(&mut file, fsize - HASH_BLK_SIZE)?);

    // Both chunks summed to zero: the file has a size but no contents
    if hash_val == fsize {
        return Err(Error::new(
            ErrorKind::InvalidData,
            "Placeholder file: has a size but no contents",
        ));
    }

    Ok(format!("{:016x}", hash_val))
}

fn main() {
    let args: Vec<String> = env::args().collect();
    if args.len() < 2 {
        eprintln!("Usage: {} <file>", args[0]);
        std::process::exit(1);
    }

    let fname = &args[1];
    let fsize = fs::metadata(fname).expect("Cannot stat file").len();
    if fsize < HASH_BLK_SIZE * 2 {
        eprintln!("File too small: minimum is 131072 bytes");
        std::process::exit(1);
    }

    let file = File::open(fname).expect("Cannot open file");
    let hash = compute_hash(file, fsize).expect("Error computing hash");
    println!("{}", hash);
}
