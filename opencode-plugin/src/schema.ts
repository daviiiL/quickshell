type Schema = Record<string, unknown>

const boolean: Schema = { type: "boolean" }
const number: Schema = { type: "number" }
const string: Schema = { type: "string" }
const maybeNumber: Schema = { type: ["number", "null"] }
const maybeString: Schema = { type: ["string", "null"] }

const objectSchema = (properties: Schema, required: readonly string[], additionalProperties: boolean): Schema =>
  ({ type: "object", properties, required, additionalProperties })

export const open = (properties: Schema = {}, required: readonly string[] = []): Schema =>
  objectSchema(properties, required, true)

export const closed = (properties: Schema, required: readonly string[] = []): Schema =>
  objectSchema(properties, required, false)

export const list = (items: Schema): Schema => ({ type: "array", items })

export const maybe = (schema: Schema): Schema => ({ anyOf: [schema, { type: "null" }] })

export const WINDOW = open(
  {
    id: number,
    title: maybeString,
    app_id: maybeString,
    pid: maybeNumber,
    workspace_id: maybeNumber,
    is_focused: boolean,
    is_floating: boolean,
    is_urgent: boolean,
    layout: open({ window_size: list(number), tile_size: list(number) }),
  },
  ["id"],
)

export const WORKSPACE = open(
  {
    id: number,
    idx: number,
    name: maybeString,
    output: maybeString,
    is_active: boolean,
    is_focused: boolean,
    is_urgent: boolean,
    active_window_id: maybeNumber,
  },
  ["id", "idx"],
)

export const OUTPUT = open({
  name: string,
  make: string,
  model: string,
  logical: maybe(open({ x: number, y: number, width: number, height: number, scale: number, transform: string })),
  current_mode: maybe(open({ width: number, height: number, refresh_rate: number })),
  mode_count: number,
  vrr_enabled: boolean,
})

export const IPC_TARGET = closed(
  {
    target: string,
    functions: list(
      closed({ name: string, args: list(closed({ name: string, type: string })), returns: string }, [
        "name",
        "args",
        "returns",
      ]),
    ),
  },
  ["target", "functions"],
)

const audioDevice = maybe(open({ name: string, volumePercent: maybeNumber, muted: boolean }))

export const STATUS = open({
  battery: open(
    {
      present: boolean,
      percent: maybeNumber,
      charging: boolean,
      onBattery: boolean,
      state: maybeString,
      timeToEmptySeconds: maybeNumber,
      timeToFullSeconds: maybeNumber,
      powerWatts: maybeNumber,
      healthPercent: maybeNumber,
    },
    ["present"],
  ),
  power: open({ profile: maybeString, profilesAvailable: boolean, onBattery: boolean }),
  network: open({
    wifiEnabled: boolean,
    wifiState: maybeString,
    wifiConnecting: boolean,
    ssid: maybeString,
    signalPercent: maybeNumber,
    ethernetConnected: boolean,
    ethernetDevice: maybeString,
    ethernetSpeedMbps: maybeNumber,
  }),
  audio: open({ ready: boolean, output: audioDevice, input: audioDevice }),
  brightness: open({ available: boolean, percent: maybeNumber, unavailableReason: maybeString }),
  bluetooth: open({
    available: boolean,
    enabled: boolean,
    discovering: boolean,
    connectedDevices: list(open({ name: maybeString, batteryPercent: maybeNumber })),
    pairedDeviceCount: number,
  }),
  idle: open({
    caffeinated: boolean,
    idleDaemonRunning: boolean,
    lockAfterSeconds: maybeNumber,
    screenOffAfterSeconds: maybeNumber,
    suspendAfterSeconds: maybeNumber,
  }),
  lock: open({ locked: boolean }),
  notifications: open({
    count: number,
    unreadCount: number,
    doNotDisturb: boolean,
    apps: list(open({ appName: maybeString, count: number })),
  }),
  theme: open({ darkMode: boolean, scheme: maybeString, wallpaperPath: maybeString, fontOffset: maybeNumber }),
  panels: open({
    leftPanelOpen: boolean,
    rightPanelOpen: boolean,
    controlCenterOpen: boolean,
    controlCenterPane: maybeString,
    appLauncherOpen: boolean,
    clipboardHistoryOpen: boolean,
    keybindHintsOpen: boolean,
    wallpaperPickerOpen: boolean,
    networkOverlayOpen: boolean,
    powerProfileOverlayOpen: boolean,
  }),
  inputMethod: open({ ready: boolean, id: maybeString, name: maybeString, code: maybeString }),
})
