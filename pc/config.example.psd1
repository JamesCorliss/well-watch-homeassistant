# Copy this file to config.psd1 and change the values. Keep the quotes.
@{
    # Serial port the Well Watch display is connected to.
    Port      = 'COM2'
    Baud      = 19200

    # The address you use for Home Assistant in your browser.
    HaUrl     = 'http://homeassistant.local:8123'

    # Any long random text. It must match well_watch_webhook_id in Home Assistant's
    # secrets.yaml. Treat it like a password. To make one, run in PowerShell:
    #   [guid]::NewGuid().ToString('N')
    WebhookId = 'CHANGE-ME'

    # Seconds between readings.
    PollSeconds = 2

    # Raw readings are kept in a "logs" folder next to the program for this many days.
    KeepDays  = 14
}
