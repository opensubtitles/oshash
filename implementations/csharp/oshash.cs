// OpenSubtitles Hash (OSHash) v2.0.0 - C# implementation.
using System;
using System.IO;

class OSHash
{
    const int ChunkSize = 65536;

    // Sum the 64KB chunk at offset as little-endian uint64 words.
    static ulong SumChunk(Stream input, long offset)
    {
        byte[] buffer = new byte[ChunkSize];
        input.Position = offset;
        for (int got = 0; got < ChunkSize; )
        {
            int n = input.Read(buffer, got, ChunkSize - got);
            if (n <= 0)
                throw new EndOfStreamException("Short read: could not read a full 64 KB chunk");
            got += n;
        }

        ulong sum = 0, first = BitConverter.ToUInt64(buffer, 0);
        bool constant = true;
        for (int i = 0; i < ChunkSize; i += sizeof(ulong))
        {
            ulong word = BitConverter.ToUInt64(buffer, i);
            if (word != first) constant = false;
            unchecked { sum += word; }
        }
        if (constant)
            throw new InvalidDataException("Placeholder file: first or last 64 KB is one repeated pattern");
        return sum;
    }

    static string ComputeHash(string filename)
    {
        using (Stream input = File.OpenRead(filename))
        {
            long streamsize = input.Length;
            if (streamsize < ChunkSize * 2)
                throw new InvalidDataException("File too small: minimum is 131072 bytes");

            ulong hash = (ulong)streamsize;
            unchecked
            {
                hash += SumChunk(input, 0);
                hash += SumChunk(input, streamsize - ChunkSize);
            }

            // Both chunks summed to zero: the file has a size but no contents
            if (hash == (ulong)streamsize)
                throw new InvalidDataException("Placeholder file: has a size but no contents");

            return hash.ToString("x16");
        }
    }

    static void Main(string[] args)
    {
        if (args.Length < 1)
        {
            Console.Error.WriteLine("Usage: oshash <file>");
            Environment.Exit(1);
        }
        Console.WriteLine(ComputeHash(args[0]));
    }
}
