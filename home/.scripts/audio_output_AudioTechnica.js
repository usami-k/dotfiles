function run(input, parameters) {
    const current = Application.currentApplication()
    current.includeStandardAdditions = true
    current.doShellScript("/opt/homebrew/bin/SwitchAudioSource -t output -u 'ATR2100x-USB Microphone'")
    current.setVolume(null, { outputVolume: 50 })
    return input;
}
