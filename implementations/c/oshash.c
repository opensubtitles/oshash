/*
 * OpenSubtitles Hash (OSHash) v2.0.0 - C implementation.
 * Algorithm: file_size + uint64_le_sum(first_64KB) + uint64_le_sum(last_64KB)
 */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>

#define CHUNK_SIZE 65536

/* Adds the 64 KB chunk at `offset` to *hash as little-endian uint64 words.
 * Returns NULL on success, or an error message if the chunk is unusable. */
static const char *add_chunk(FILE *handle, uint64_t offset, uint64_t *hash) {
    uint64_t words[CHUNK_SIZE / sizeof(uint64_t)];
    size_t i;

    if (fseek(handle, (long)offset, SEEK_SET) != 0 ||
        fread(words, 1, CHUNK_SIZE, handle) != CHUNK_SIZE)
        return "Short read: could not read a full 64 KB chunk";

    /* Every word equals the next one: all zeros, all FF, or another fill */
    if (memcmp(words, words + 1, CHUNK_SIZE - sizeof(uint64_t)) == 0)
        return "Placeholder file: first or last 64 KB is one repeated pattern";

    for (i = 0; i < CHUNK_SIZE / sizeof(uint64_t); i++)
        *hash += words[i];
    return NULL;
}

/* Returns NULL on success, or an error message if the file can't be hashed. */
const char *compute_hash(FILE *handle, uint64_t *result) {
    uint64_t hash, fsize;
    const char *error;

    fseek(handle, 0, SEEK_END);
    fsize = ftell(handle);
    if (fsize < CHUNK_SIZE * 2) return "File too small: minimum is 131072 bytes";

    hash = fsize;
    if ((error = add_chunk(handle, 0, &hash)) != NULL) return error;
    if ((error = add_chunk(handle, fsize - CHUNK_SIZE, &hash)) != NULL) return error;

    /* Both chunks summed to zero: the file has a size but no contents */
    if (hash == fsize) return "Placeholder file: has a size but no contents";

    *result = hash;
    return NULL;
}

int main(int argc, char *argv[]) {
    FILE *handle;
    uint64_t myhash;
    const char *error;

    if (argc < 2) {
        fprintf(stderr, "Usage: %s <file>\n", argv[0]);
        return 1;
    }

    handle = fopen(argv[1], "rb");
    if (!handle) {
        fprintf(stderr, "Error opening file: %s\n", argv[1]);
        return 1;
    }

    error = compute_hash(handle, &myhash);
    if (error != NULL) {
        fprintf(stderr, "%s\n", error);
        fclose(handle);
        return 1;
    }
    printf("%016lx\n", myhash);

    fclose(handle);
    return 0;
}
