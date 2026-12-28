# URD, a time series database

URD keeps numbers that change over time, takes little room for them, answers questions about them, and does not lose what it said it had kept. It is one
program of about 100 KB with no server and nothing to install, for Linux and Windows. All of it is PARENA, `main` included; it calls the C library and the
operating system for files, clocks and number formatting, and nothing else. Urd is the Norn of what has been.

```
$ urd write prices scan.txt
wrote 2 points
$ urd query prices "avg(price) where realm=Whitemane every 1h by item"
item=2589
  2026-12-27T23:00:00Z  1250
  2026-12-28T00:00:00Z  1300
$ urd query prices "change(price) from -7d by item top 10"       # what rose the most this week
```

## Use

```
urd write   <database> [file] [--precision s|ms|us|ns] [--no-sync]     lines in, from the file or standard input
urd query   <database> "<question>" [--csv|--json] [--explain]
urd series  <database> ["price where realm=Whitemane"]                 what there is
urd info    <database>                                                 how much, from when, how big
urd compact <database> [--keep 90d]                                    into one segment, letting go of what is older
urd verify  <database>                                                 every byte against its checksum
urd dump    <database>                                                 everything, as lines (write them back with --precision ms)
urd bench   <new database> [series] [points each]
```

A database is a folder, made by the first `write`. It ends with 0 when all is well, 1 when it was asked something it does not understand (lines it could
not read are named by number; the good ones are kept), 2 when the disk or the database is at fault.

**A line** is InfluxDB's line protocol, so whatever can write to that can write to this. The time is in seconds unless `--precision` says otherwise, and now if left out:

```
price,item=2589,realm=Whitemane value=1250 1798414600
mail,item=2592 count=3,gold=1.25                              two series, mail.count and mail.gold
```

**A question** is a measurement, or something worked out from one, and then any of these in any order:

| | |
|---|---|
| `avg min max sum count first last change median p90 stddev` | `median(price)`; `p90` is any `p1` to `p99`; `change` is the last less the first |
| `where item=2589 and realm!=Whitemane` | `=`, `!=`, `~` contains, `!~` does not (both whatever the case); quotes round a value with spaces; `item=""` is not having the tag |
| `from -7d to now` | or `1798414600`, `2026-12-27`, `2026-12-27T20:15`. UTC. `to` itself is left out |
| `every 1h` | one number for each `10s`, `5m`, `1h`, `1d`, `1w`, lined up with the clock. Stretches with nothing in them are left out |
| `by item`, `by realm, item`, `by *` | one line for each; `by *` is each series by itself. Without it everything is taken together |
| `top 10`, `bottom 10`, `limit 100` | |

## How it works

**Coding.** Points of one series are cut into chunks of 1,024 or fewer. Times are kept as the difference between differences, so a reading every minute costs one bit; values
as the bits that differ from the last one (both from Facebook's Gorilla paper, VLDB 2015). When every value in a chunk is a whole number, their differences are tried too, and the
shorter way is kept: prices in copper are whole, and XOR is bad at those.

**Writing.** A point goes to the end of a journal and into memory. `write` forces the journal to the disk before it says how many points it wrote. At a million points
memory becomes a *segment*: sorted, coded, never changed again, with its index at the end. A small file, the MANIFEST, names the segments and the journal that count. It is only
ever replaced whole, by renaming a new one over it, so there is no moment at which a crash leaves half of anything: what the MANIFEST does not name does not exist and is swept up
by the next `write`. Every record, chunk and index has a CRC-32.

**Reading.** The index is read when the database is opened. It holds the count, sum, least, most, first and last of every chunk, so a chunk that lies wholly inside one of the
stretches asked about is answered without reading it. `--explain` says how many chunks had to be read.

**Late and corrected points.** They may come in any order. Two points of one series with the same time are one point, and the later written counts. That is settled while reading, and
for good when segments are merged; until then `info` counts such a point twice, and questions do not. Merging happens by itself at eight segments, taking the small new ones and leaving a big old one until what has come since is half its size, so each point is
rewritten a few times over the life of the database and not every time.

**Memory** is one fixed block, 312 MB of address space of which only what is touched is used. There is no `malloc`.

| file | |
|---|---|
| `urd_sys.prn` | the memory map, CRC-32, strings, numbers and dates |
| `urd_posix.prn`, `urd_win.prn` | files, locks, clocks: one of the two is built in |
| `urd_code.prn` | the bit stream, the coding of a chunk, sorting points |
| `urd_store.prn` | the journal, segments, the MANIFEST, reading in time order, merging |
| `urd_query.prn` | the question language and the answers |
| `urd_main.prn` | lines in, and the commands |

## How well

Two CPU cores of a 2.3 GHz Xeon in the cloud, 2026-12-27, files already in the system's cache. The data is `urd bench`: made-up prices of 1,000 items, 2,000 each, an hour
apart give or take a minute, in whole copper, a price at its usual level more often than not. Real prices will do better or worse. SQLite 3.55 has the same two million points in
`(item, t, v, primary key (item, t)) without rowid`, asked from Python with the connection already open; URD's times are of the whole program, start to end.

| | URD | SQLite |
|---|---|---|
| bytes a point (16 before coding) | **2.6** | 18.1 |
| average of each item | **2.0 ms** | 79 ms |
| daily average of each item, 84,000 numbers | **127 ms** | 494 ms |
| hourly highest of one item | 2.3 ms | **0.7 ms** |

Writing two million points from a text file, coded and on the disk, takes 0.4 s, about 5 million a second. Other data, 400,000 points each: a thermometer read every ten seconds takes 2.9 bytes a point;
random numbers at random times, the worst there is, 10.3.

## How it is tested

`make test-urd` (`tests/tsdb/run.py`). The judge is a model of the database written in Python that shares nothing with it.

* random points, late, twice, in several writes with compactions between, come back bit for bit (-0, the least and the greatest doubles too)
* hundreds of random questions have the model's answers, many of them with their edges just where chunks begin and end
* the journal cut short at every one of its bytes: nothing confirmed is lost, and writing goes on from there
* the program killed at each step of putting a segment in place, and again while recovering from that; and killed at random moments while writing
* one bit changed anywhere in a segment, 150 times: `verify` finds it, and no wrong answer is ever given for a right one
* 3.4 million points of one series in no order at all, with 100,000 of them corrected

Bugs were planted to see that the suite finds them. **Not tested:** a real power cut. The tests kill the program, not the machine, so that `fsync` is called where it
should be rests on reading the code. `SEED=n` and `ROUNDS=n` give other and more data.

## Limits

* one user at a time: others wait up to ten seconds for their turn, readers too
* 65,536 series, and every one is looked at to find those with a tag; an index of tags is what a bigger one would need
* 262,144 stretches of time in one answer; a median among at most three million points at once
* the whole index is read at every start (2 ms for two million points)
* times are kept in milliseconds; values are 64-bit floating point, and not NaN or infinity
* it is a program, not a server: nothing listens on a network

## Build

`scripts/build_urd.sh linux|windows <out>`; needs LLVM 18, gcc, and for Windows mingw-w64.
