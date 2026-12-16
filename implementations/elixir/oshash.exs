#!/usr/bin/env elixir
# OpenSubtitles Hash (OSHash) v2.0.0 - Elixir implementation.

defmodule OSHash do
  import Bitwise

  @chunk_size 65536

  def compute_hash(filepath) do
    {:ok, stat} = File.stat(filepath)
    fsize = stat.size

    if fsize < @chunk_size * 2 do
      raise "File too small: minimum is 131072 bytes"
    end

    {:ok, file} = :file.open(filepath, [:binary, :read])

    # Hash first 64KB
    {:ok, head_data} = :file.read(file, @chunk_size)
    head_hash = sum_chunk(head_data)

    # Hash last 64KB
    :file.position(file, {:bof, max(0, fsize - @chunk_size)})
    {:ok, tail_data} = :file.read(file, @chunk_size)
    tail_hash = sum_chunk(tail_data)

    :file.close(file)

    hash = band(fsize + head_hash + tail_hash, 0xFFFFFFFFFFFFFFFF)

    # Both chunks summed to zero: the file has a size but no contents
    if hash == fsize do
      raise "Placeholder file: has a size but no contents"
    end

    hash |> Integer.to_string(16) |> String.downcase() |> String.pad_leading(16, "0")
  end

  defp sum_chunk(data) when byte_size(data) != @chunk_size do
    raise "Short read: could not read a full 64 KB chunk"
  end

  defp sum_chunk(data) do
    # One 8-byte pattern repeated: all zeros, all FF, or another fill
    if binary_part(data, 8, @chunk_size - 8) == binary_part(data, 0, @chunk_size - 8) do
      raise "Placeholder file: first or last 64 KB is one repeated pattern"
    end

    sum_chunk(data, 0)
  end

  defp sum_chunk(<<val::unsigned-little-integer-size(64), rest::binary>>, acc) do
    sum_chunk(rest, band(acc + val, 0xFFFFFFFFFFFFFFFF))
  end

  defp sum_chunk(<<>>, acc), do: acc
end

case System.argv() do
  [filepath | _] ->
    IO.puts(OSHash.compute_hash(filepath))
  _ ->
    IO.puts(:stderr, "Usage: elixir oshash.exs <file>")
    System.halt(1)
end
