#!/usr/bin/env python3
"""The app's own voices: what is voiced, by whom, and how it is packed.

    python3 scripts/build-voices.py generate WORK [pack ...]   ElevenLabs -> WORK/raw/*.mp3
    python3 scripts/build-voices.py pack WORK                  WORK/raw -> the app and the site

Each line is looked up by a hash of its exact text (VoicePack.key in
Word7000Core), so after a text changes only that line needs a new clip: run
both again with the same WORK folder and only what is missing is voiced.
Lines left out (WORK/skip.json, a list of "en|text" keys whose clip did not
pass the listening check) are read by the iPhone.

Needs ffmpeg and pypinyin; ELEVENLABS_API_KEY for generate.
"""
import hashlib, json, os, queue, re, struct, subprocess, sys, threading, time, unicodedata, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RESOURCES = os.path.join(ROOT, 'ios/Word7000/Resources')
CORE = os.path.join(ROOT, 'ios/Packages/Word7000Core/Sources/Word7000Core/Resources')
SITE = os.path.join(ROOT, 'public/voice')
MODEL = 'eleven_v4'

# ElevenLabs voices. The cat asks, one steady voice answers for the learner,
# words have a clear teacher's voice, and examples take turns so they do not
# all sound the same. Chinese is always a Taiwan Mandarin voice.
CAT_EN, ME_EN, WORD_EN = 'cgSgspJ2msm6clMCkdW9', 'iP95p4xoKVk53GoZ742B', 'XrExE9yKIg1WjnnlVkGX'  # Jessica, Chris, Matilda
CAT_ZH, ME_ZH, WORD_ZH = 'W0geWfW9qmnEg7xuqNoN', 'fQj4gJSexpu8RDE2Ii5m', 'Z8Aisvg1z70p27kGvkZZ'  # Yu-Ting, Yu, Ling
EXAMPLES_EN = [CAT_EN, ME_EN, 'EXAVITQu4vr4xnSDxMaL', 'bIHbv24MWmeRgasZH58o', 'hpp4J3VqNfWAUOO0d1Us', 'cjVigY5qzO86Huf0OWal']
EXAMPLES_ZH = ['9lHjugDhwqoxA5MhX0az', ME_ZH, 'gU2KtIu9OZWy3KqiqNj6', 'kbrsaic1zriFXx1pgRYN']

# The preview keys in Settings (SpeechSettingsView).
PREVIEW = {'en': 'Take your time. A little practice each day makes a real difference.', 'zh': '慢慢來，每天練習一點，就能看見自己的進步。'}


def read(*path):
    with open(os.path.join(*path), encoding='utf-8') as file:
        return json.load(file)


def key(language, text):
    value = 0xcbf29ce484222325
    for byte in f'{language}|{text}'.encode():
        value = ((value ^ byte) * 0x100000001b3) & 0xffffffffffffffff
    return value


def toneless(text):
    return re.sub(r"[^a-z]", '', ''.join(c for c in unicodedata.normalize('NFD', text.lower()) if not unicodedata.combining(c)))


def odd_readings():
    """Chinese words a voice would likely read another way than the app teaches
    (single characters with several readings, Taiwan's own readings)."""
    from pypinyin import Style, pinyin
    odd = set()
    for word in read(RESOURCES, 'words-zh.json'):
        text, taught = word['meaningZh'], word['pronunciation']
        usual = ''.join(part[0] for part in pinyin(text, style=Style.TONE))
        bare = lambda s: re.sub(r"[\s'’]", '', s.lower())
        if toneless(taught) != toneless(usual) or (len(text) == 1 and bare(taught) != bare(usual)):
            odd.add(text)
    return odd


def lines():
    items = {}

    def add(pack, language, text, voice, word=False):
        text = text.strip()
        if text:
            items.setdefault(f'{language}|{text}', dict(pack=pack, language=language, text=text, voice=voice, word=word))

    def pick(voices, text):
        return voices[int(hashlib.sha1(text.encode()).hexdigest(), 16) % len(voices)]

    words, taiwan = read(RESOURCES, 'words.json'), read(RESOURCES, 'words-zh.json')
    asked, asked_zh = read(CORE, 'speaking-prompts.json')['records'], read(CORE, 'speaking-zh.json')['records']
    add('talk-en', 'en', PREVIEW['en'], CAT_EN)
    add('talk-zh', 'zh', PREVIEW['zh'], CAT_ZH)
    for record in asked:
        add('talk-en', 'en', record['question'], CAT_EN)
        add('talk-en', 'en', record['answerEn'], ME_EN)
    own = {record['id'] for record in asked_zh}
    for record in asked_zh:
        add('talk-zh', 'zh', record['questionZh'], CAT_ZH)
        add('talk-zh', 'zh', record['answerZh'], ME_ZH)
    # Taiwan Mandarin words that borrow the English bank's question (SpeakingPractice.entry).
    by_word = {record['word'].lower(): record for record in asked}
    for word in taiwan:
        record = by_word.get(word['word'].lower())
        if word['id'] not in own and record and record['keywordZh'] in re.split('[；;、，,/]', word['meaningZh']):
            add('talk-zh', 'zh', record['questionZh'], CAT_ZH)
            add('talk-zh', 'zh', record['answerZh'], ME_ZH)
    for word in words:
        add('words-en', 'en', word['word'], WORD_EN, word=True)
    odd = odd_readings()
    for word in taiwan:
        if word['meaningZh'] not in odd:
            add('words-zh', 'zh', word['meaningZh'], WORD_ZH, word=True)
    for word in words:
        add('examples', 'en', word['example'], pick(EXAMPLES_EN, word['example']))
    for word in taiwan:
        add('examples', 'zh', word['exampleZh'], pick(EXAMPLES_ZH, word['exampleZh']))
    return items


def raw(work, name):
    return os.path.join(work, 'raw', hashlib.sha1(name.encode()).hexdigest()[:16] + '.mp3')


def speak(item, path):
    # A full stop gives a word on its own a settled, falling end.
    text = item['text'] + (('.' if item['language'] == 'en' else '。') if item['word'] else '')
    body = json.dumps({'text': text, 'model_id': MODEL, 'language_code': item['language']}).encode()
    request = urllib.request.Request(
        f'https://api.elevenlabs.io/v1/text-to-speech/{item["voice"]}?output_format=mp3_44100_128', data=body,
        headers={'xi-api-key': os.environ.get('ELEVENLABS_API_KEY', 'proxy'), 'content-type': 'application/json'})
    with urllib.request.urlopen(request, timeout=60) as response:
        data = response.read()
        with open(path + '.part', 'wb') as file:
            file.write(data)
        os.rename(path + '.part', path)
        return int(response.headers.get('character-cost') or 0)


def generate(work, packs):
    os.makedirs(os.path.join(work, 'raw'), exist_ok=True)
    jobs = queue.Queue()
    for name, item in lines().items():
        if (not packs or item['pack'] in packs) and not os.path.exists(raw(work, name)):
            jobs.put((name, item))
    total, lock, state = jobs.qsize(), threading.Lock(), dict(done=0, credits=0, stop=False)
    print(f'{total} lines to voice', flush=True)

    def run():
        while not state['stop']:
            try:
                name, item = jobs.get_nowait()
            except queue.Empty:
                return
            for attempt in range(6):
                try:
                    cost = speak(item, raw(work, name))
                except urllib.error.HTTPError as error:
                    message = error.read()[:300]
                    if b'quota' in message or error.code in (401, 402):
                        print('STOPPED', error.code, message, flush=True)
                        state['stop'] = True
                        return
                except OSError as error:
                    message = error
                else:
                    with lock:
                        state['done'] += 1
                        state['credits'] += cost
                        if state['done'] % 200 == 0:
                            print(f"{state['done']} / {total}, {state['credits']} credits", flush=True)
                    break
                time.sleep(2 * (attempt + 1))
            else:
                print('FAILED', name, message, flush=True)

    threads = [threading.Thread(target=run) for _ in range(3)]  # the plan's limit
    for thread in threads: thread.start()
    for thread in threads: thread.join()
    print(f"voiced {state['done']}, {state['credits']} credits", flush=True)


# Silence off both ends, one loudness for all, Opus (CAF is the container iOS plays it from).
CLEAN = ('silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.04,areverse,'
         'silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.12,areverse,loudnorm=I=-16:TP=-1.5:LRA=11')


def encode(work, name):
    source = raw(work, name)
    target = os.path.join(work, 'caf', os.path.basename(source)[:-4] + '.caf')
    if not os.path.exists(target) or os.path.getmtime(target) < os.path.getmtime(source):
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', source, '-af', CLEAN, '-ar', '48000', '-ac', '1', '-c:a', 'libopus',
                        '-b:a', '20k', '-application', 'voip', '-map_metadata', '-1', '-f', 'caf', target + '.part'], check=True)
        os.rename(target + '.part', target)
    with open(target, 'rb') as file:
        return file.read()


def write_pack(path, clips):
    """See VoicePack.swift for the layout."""
    clips = sorted(clips.items())
    offset, index = 8 + 16 * len(clips), bytearray(b'WCV1' + struct.pack('<I', len(clips)))
    for number, clip in clips:
        index += struct.pack('<QII', number, offset, len(clip))
        offset += len(clip)
    with open(path, 'wb') as file:
        file.write(index)
        for _, clip in clips:
            file.write(clip)
    print(f'{os.path.relpath(path, ROOT)}: {len(clips)} clips, {offset / 1e6:.1f} MB')


def pack(work):
    os.makedirs(os.path.join(work, 'caf'), exist_ok=True)
    skip = set(read(work, 'skip.json')) if os.path.exists(os.path.join(work, 'skip.json')) else set()
    items = lines()
    ready = [name for name in items if name not in skip and os.path.exists(raw(work, name))]
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        clips = dict(zip(ready, pool.map(lambda name: encode(work, name), ready)))
    packs = {}
    for name in ready:
        number = key(items[name]['language'], items[name]['text'])
        assert number not in packs.setdefault(items[name]['pack'], {}), f'two lines share a key: {name}'
        packs[items[name]['pack']][number] = clips[name]
    for name, own in packs.items():
        if name != 'examples':
            write_pack(os.path.join(RESOURCES, f'voice-{name}.bin'), own)
    # Examples are fetched one by one; the app has only the list of them.
    examples = packs.get('examples', {})
    os.makedirs(SITE, exist_ok=True)
    keep = {f'{number:016x}.caf' for number in examples}
    for old in set(os.listdir(SITE)) - keep:
        os.remove(os.path.join(SITE, old))
    for number, clip in examples.items():
        path = os.path.join(SITE, f'{number:016x}.caf')
        if not os.path.exists(path) or open(path, 'rb').read() != clip:
            with open(path, 'wb') as file:
                file.write(clip)
    if examples:
        write_pack(os.path.join(RESOURCES, 'voice-examples.bin'), dict.fromkeys(examples, b''))
        print(f'public/voice: {len(examples)} clips, {sum(map(len, examples.values())) / 1e6:.1f} MB')
    print(f'{len(items) - len(ready)} lines without a clip')


if __name__ == '__main__':
    if len(sys.argv) < 3 or sys.argv[1] not in ('generate', 'pack'):
        sys.exit(__doc__)
    generate(sys.argv[2], sys.argv[3:]) if sys.argv[1] == 'generate' else pack(sys.argv[2])
