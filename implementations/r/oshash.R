#!/usr/bin/env Rscript
# OpenSubtitles Hash (OSHash) v2.0.0 - R implementation.
# Uses split 32-bit arithmetic to handle 64-bit values.

CHUNK_SIZE <- 65536L

hex4 <- function(val) {
  # Convert 0-65535 to 4-char hex
  h <- format(as.hexmode(as.integer(val)))
  paste0(paste(rep("0", 4 - nchar(h)), collapse = ""), h)
}

to_hex8 <- function(val) {
  val <- floor(val) %% (2^32)
  paste0(hex4(floor(val / 65536)), hex4(val %% 65536))
}

compute_hash <- function(filepath) {
  fsize <- file.info(filepath)$size
  if (fsize < CHUNK_SIZE * 2) stop("File too small: minimum is 131072 bytes")

  con <- file(filepath, "rb")
  on.exit(close(con))

  # Seed hi/lo from the size as exact hex (file.info()$size is a double and
  # loses precision past 2^53; shell printf renders the full uint64). Each
  # 8-hex half is < 2^32, exact in a double.
  sizehex <- system(paste0("printf '%016x' \"$(stat -L -c%s -- ", shQuote(filepath), ")\""),
                    intern = TRUE)
  phex <- function(h) {
    v <- 0
    for (i in seq_len(nchar(h))) v <- v * 16 + strtoi(substr(h, i, i), 16L)
    v
  }
  hi <- phex(substr(sizehex, 1, 8))
  lo <- phex(substr(sizehex, 9, 16))
  size_hi <- hi
  size_lo <- lo

  add_to_hash <- function(bytes8) {
    v_lo <- as.numeric(bytes8[1]) + as.numeric(bytes8[2]) * 256 +
            as.numeric(bytes8[3]) * 65536 + as.numeric(bytes8[4]) * 16777216
    v_hi <- as.numeric(bytes8[5]) + as.numeric(bytes8[6]) * 256 +
            as.numeric(bytes8[7]) * 65536 + as.numeric(bytes8[8]) * 16777216

    lo <<- lo + v_lo
    hi <<- hi + v_hi

    if (lo >= 2^32) {
      hi <<- hi + floor(lo / 2^32)
      lo <<- lo %% 2^32
    }
    if (hi >= 2^32) {
      hi <<- hi %% 2^32
    }
  }

  add_chunk <- function() {
    chunk <- readBin(con, "raw", n = CHUNK_SIZE)
    if (length(chunk) != CHUNK_SIZE) {
      stop("Short read: could not read a full 64 KB chunk")
    }
    # One 8-byte pattern repeated: all zeros, all FF, or another fill
    if (identical(chunk[9:CHUNK_SIZE], chunk[1:(CHUNK_SIZE - 8L)])) {
      stop("Placeholder file: first or last 64 KB is one repeated pattern")
    }
    for (i in seq_len(8192)) add_to_hash(chunk[(i * 8 - 7):(i * 8)])
  }

  # Hash first 64KB
  add_chunk()

  # Hash last 64KB
  seek(con, fsize - CHUNK_SIZE)
  add_chunk()

  # Both chunks summed to zero: the file has a size but no contents
  if (hi == size_hi && lo == size_lo) {
    stop("Placeholder file: has a size but no contents")
  }

  paste0(to_hex8(hi), to_hex8(lo))
}

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 1) {
  cat("Usage: Rscript oshash.R <file>\n", file = stderr())
  quit(status = 1)
}

cat(compute_hash(args[1]), "\n")
