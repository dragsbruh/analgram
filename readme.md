# analgram

_**anal**_yze-ana_**grams**_

a super fast way to find the file with the largest anagrams, where the words are newline-separated.

## how does it work?

calculates a simple hash for each word.

```zig
var hash1: u64 = 0;
var hash2: u64 = 0;

for (word) |char| {
    hash1 += char * 1423; // <- random prime numbers, you can use a bigger ones to avoid collisions but this worked for me
    hash2 ^= char * 1877;
}

const hash: u64 = (hash1 << 32) | hash2;
```

this hash should, in theory be independent of the order or the characters, so `aab` and `aba` should produce the same hash.

## usage

```bash
analgram <file1> <file2>
```
