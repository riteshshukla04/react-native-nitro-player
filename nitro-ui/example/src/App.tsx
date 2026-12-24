import { useEffect, useMemo, useRef, useState } from 'react'
import { Platform } from 'nitro-ui-core'
import {
  TapGestureRecognizer,
  Text,
  View,
  useSafeAreaInsets,
} from 'nitro-ui-renderer'
import {
  CastButton,
  Equalizer,
  PlayerQueue,
  TrackPlayer,
  useNowPlaying,
  useOnChangeTrack,
  useOnPlaybackProgressChange,
  useOnPlaybackStateChange,
  type TrackItem,
} from 'nitro-ui-player'

const tracks: TrackItem[] = [
  {
    id: '1',
    title: 'Sunset Drive',
    artist: 'Lofi Beats',
    album: 'Chill Vibes',
    duration: 182,
    url: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
    artwork: null,
    extraPayload: { genre: 'Lofi', rating: 4.5, favorite: true },
  },
  {
    id: '2',
    title: 'Midnight Rain',
    artist: 'Nightfall',
    album: 'Dreamscapes',
    duration: 204,
    url: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-2.mp3',
    artwork: null,
  },
  {
    id: '3',
    title: 'Ocean Breeze',
    artist: 'Wavelength',
    album: 'Tides',
    duration: 300,
    url: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-3.mp3',
    artwork: null,
  },
]

// Logged with a fixed prefix so a test run can follow the player from the device log.
function log(message: string): void {
  console.log(`NITRO_PLAYER ${message}`)
}

let setupStarted = false

async function setUp(): Promise<void> {
  await TrackPlayer.configure({ showInNotification: true })
  const playlistId = await PlayerQueue.createPlaylist(
    'NitroUI demo',
    'Sample tracks'
  )
  await PlayerQueue.addTracksToPlaylist(playlistId, tracks)
  await PlayerQueue.loadPlaylist(playlistId, 0)
  const stored = PlayerQueue.getPlaylist(playlistId)
  log(
    `ready platform=${Platform.OS} playlist=${playlistId} tracks=${stored?.tracks.length ?? 0} payload=${JSON.stringify(stored?.tracks[0]?.extraPayload ?? null)}`
  )
}

function Button({ title, onPress }: { title: string; onPress: () => void }) {
  const onPressRef = useRef(onPress)
  onPressRef.current = onPress
  const tap = useMemo(() => {
    const recognizer = new TapGestureRecognizer()
    recognizer.onTap = () => onPressRef.current()
    return recognizer
  }, [])
  useEffect(() => () => tap.dispose(), [tap])
  return (
    <View
      gestureRecognizers={[tap]}
      layout={{ paddingTop: 10, paddingBottom: 10, paddingLeft: 14, paddingRight: 14, marginRight: 8, marginBottom: 8 }}
      style={{ background: '#1E88E5', cornerRadius: 8 }}
    >
      <Text color="#FFFFFF" fontWeight="semibold">
        {title}
      </Text>
    </View>
  )
}

function formatTime(seconds: number): string {
  const whole = Math.max(0, Math.floor(seconds))
  const minutes = Math.floor(whole / 60)
  const rest = String(whole % 60).padStart(2, '0')
  return `${minutes}:${rest}`
}

function run(label: string, action: () => Promise<unknown>): void {
  action().then(
    () => log(`${label} ok`),
    (error: unknown) => log(`${label} failed ${String(error)}`)
  )
}

export function App() {
  const insets = useSafeAreaInsets()
  const [status, setStatus] = useState('setting up')
  const [equalizerOn, setEqualizerOn] = useState(false)
  const nowPlaying = useNowPlaying()
  const { state } = useOnPlaybackStateChange()
  const { position, totalDuration } = useOnPlaybackProgressChange()
  const { track } = useOnChangeTrack()

  useEffect(() => {
    if (setupStarted) return
    setupStarted = true
    setUp().then(
      () => setStatus('ready'),
      (error: unknown) => {
        log(`setup failed ${String(error)}`)
        setStatus(`setup failed: ${String(error)}`)
      }
    )
  }, [])

  useEffect(() => {
    if (state !== undefined) log(`state=${state}`)
  }, [state])

  useEffect(() => {
    if (track) log(`track=${track.id} title=${track.title}`)
  }, [track])

  useEffect(() => {
    if (position > 0) log(`progress=${position.toFixed(1)}/${totalDuration.toFixed(1)}`)
  }, [Math.floor(position / 5)])

  const current = nowPlaying.currentTrack

  return (
    <View
      layout={{ flex: 1, paddingTop: insets.top + 16, paddingLeft: 20, paddingRight: 20 }}
      style={{ background: '#FFFFFF' }}
    >
      <View layout={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' }}>
        <Text fontSize={28} fontWeight="bold">
          Nitro Player
        </Text>
        <CastButton size={28} hideWhenNoDevices={false} />
      </View>
      <Text layout={{ marginTop: 4 }} color="#666666">
        NitroUI · {Platform.OS} · {status}
      </Text>

      <View layout={{ marginTop: 32 }}>
        <Text fontSize={22} fontWeight="semibold">
          {current?.title ?? 'Nothing playing'}
        </Text>
        <Text layout={{ marginTop: 4 }} color="#666666">
          {current ? `${current.artist} — ${current.album}` : ' '}
        </Text>
        <Text layout={{ marginTop: 12 }}>
          {`${state ?? 'stopped'} · ${formatTime(position)} / ${formatTime(totalDuration)}`}
        </Text>
      </View>

      <View layout={{ marginTop: 24, flexDirection: 'row', flexWrap: 'wrap' }}>
        <Button title="Previous" onPress={() => run('previous', () => TrackPlayer.skipToPrevious())} />
        <Button title="Play" onPress={() => run('play', () => TrackPlayer.play())} />
        <Button title="Pause" onPress={() => run('pause', () => TrackPlayer.pause())} />
        <Button title="Next" onPress={() => run('next', () => TrackPlayer.skipToNext())} />
        <Button title="+15s" onPress={() => run('seek', () => TrackPlayer.seek(position + 15))} />
        <Button
          title={equalizerOn ? 'EQ off' : 'EQ on'}
          onPress={() =>
            run('equalizer', async () => {
              await Equalizer.setEnabled(!equalizerOn)
              setEqualizerOn(!equalizerOn)
            })
          }
        />
      </View>

      <View layout={{ marginTop: 24 }}>
        {tracks.map((item) => (
          <Text
            key={item.id}
            layout={{ marginBottom: 6 }}
            color={current?.id === item.id ? '#1E88E5' : '#222222'}
          >
            {`${item.id}. ${item.title} — ${item.artist}`}
          </Text>
        ))}
      </View>
    </View>
  )
}
