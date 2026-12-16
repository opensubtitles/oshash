/*
 * OpenSubtitles Hash (OSHash) v2.0.0 - C++ implementation.
 */
#include <iostream>
#include <fstream>
#include <iomanip>
#include <cstdint>
#include <cstring>
#include <stdexcept>

#define CHUNK_SIZE 65536

// Sum the 64 KB chunk at `offset` as little-endian uint64 words.
uint64_t sum_chunk(std::ifstream &f, uint64_t offset) {
    uint64_t words[CHUNK_SIZE / sizeof(uint64_t)];

    f.seekg(offset, std::ios::beg);
    if (!f.read(reinterpret_cast<char*>(words), CHUNK_SIZE))
        throw std::runtime_error("Short read: could not read a full 64 KB chunk");

    // Every word equals the next one: all zeros, all FF, or another fill
    if (std::memcmp(words, words + 1, CHUNK_SIZE - sizeof(uint64_t)) == 0)
        throw std::runtime_error("Placeholder file: first or last 64 KB is one repeated pattern");

    uint64_t sum = 0;
    for (uint64_t word : words)
        sum += word;
    return sum;
}

uint64_t compute_hash(std::ifstream &f) {
    f.seekg(0, std::ios::end);
    uint64_t fsize = f.tellg();
    if (fsize < CHUNK_SIZE * 2)
        throw std::runtime_error("File too small: minimum is 131072 bytes");

    uint64_t hash = fsize + sum_chunk(f, 0) + sum_chunk(f, fsize - CHUNK_SIZE);

    // Both chunks summed to zero: the file has a size but no contents
    if (hash == fsize)
        throw std::runtime_error("Placeholder file: has a size but no contents");

    return hash;
}

int main(int argc, char *argv[]) {
    if (argc < 2) {
        std::cerr << "Usage: " << argv[0] << " <file>" << std::endl;
        return 1;
    }

    std::ifstream f(argv[1], std::ios::in | std::ios::binary);
    if (!f.is_open()) {
        std::cerr << "Error opening file" << std::endl;
        return 1;
    }

    try {
        uint64_t myhash = compute_hash(f);
        std::cout << std::setw(16) << std::setfill('0') << std::hex << myhash << std::endl;
    } catch (const std::exception &e) {
        std::cerr << e.what() << std::endl;
        return 1;
    }

    f.close();
    return 0;
}
