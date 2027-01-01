# Local transcription and summaries on a Mac

This tests whether a Mac with Apple silicon can do Whishper's work on its own:

- transcription with Parakeet and speaker detection, using [FluidAudio](https://github.com/FluidInference/FluidAudio)
- summaries and action items, using [Ollama](https://ollama.com) on the same Mac

It takes recordings from a Whishper Reloaded server and compares the results with the transcripts there. The recordings only travel between your server and your Mac.

## What you need

- a Mac with Apple silicon, macOS 14 or newer, 18 GB of free disk space and at least 16 GB of memory (the models were chosen for 18 GB)
- Xcode 16 or newer, or the matching developer tools: `xcode-select --install`
- Ollama from <https://ollama.com/download>

## How to run it

```bash
git clone https://github.com/tomorrowflow/quiet-guest.git
cd quiet-guest/mac-test
./setup.sh
./run.sh http://<whishper-server>:8081 <transcription id>
```

`setup.sh` tells you if something is missing, then builds the programs and downloads the models (about 11 GB). If it is interrupted, start it again; it continues with the next missing part. The transcription ID is the last part of the address when a transcription is open in Whishper. Name its speakers first, so that they can be compared.

The report is in `work/results/report.md`, next to the transcripts and summaries. To remove everything, delete the `work` folder and `~/Library/Application Support/FluidAudio`, and run `ollama rm gemma4:12b`.

Another language model: `SUMMARY_MODEL=<name> ./run.sh …`
