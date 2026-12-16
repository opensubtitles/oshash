// OpenSubtitles Hash (OSHash) v2.0.0 - F# implementation.
// Algorithm: file_size + sum_le_u64(first_64KB) + sum_le_u64(last_64KB)
open System
open System.IO

let chunkSize = 65536

// Sum the 64KB chunk at offset as little-endian uint64 words.
let sumChunk (stream: FileStream) (offset: int64) =
    let buffer = Array.zeroCreate<byte> chunkSize
    stream.Position <- offset
    let mutable got = 0
    while got < chunkSize do
        let n = stream.Read(buffer, got, chunkSize - got)
        if n <= 0 then failwith "Short read: could not read a full 64 KB chunk"
        got <- got + n

    let words = Array.init (chunkSize / 8) (fun i -> BitConverter.ToUInt64(buffer, i * 8))
    if Array.forall (fun w -> w = words.[0]) words then
        failwith "Placeholder file: first or last 64 KB is one repeated pattern"
    Array.fold (+) 0UL words

let computeHash (filepath: string) =
    use stream = File.OpenRead(filepath)
    let filesize = stream.Length
    if filesize < int64 (chunkSize * 2) then
        failwith "File too small: minimum is 131072 bytes"

    let hash = uint64 filesize + sumChunk stream 0L + sumChunk stream (filesize - int64 chunkSize)

    // Both chunks summed to zero: the file has a size but no contents
    if hash = uint64 filesize then
        failwith "Placeholder file: has a size but no contents"

    sprintf "%016x" hash

[<EntryPoint>]
let main argv =
    if argv.Length < 1 then
        eprintfn "Usage: oshash <file>"
        1
    else
        printfn "%s" (computeHash argv.[0])
        0
