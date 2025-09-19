{
  title: "Voice Monkey",

  # =========================
  # CONNECTION
  # =========================
  connection: {
    fields: [
      {
        name: "api_base",
        label: "API base URL",
        control_type: "url",
        default: "https://api-v2.voicemonkey.io",
        optional: false,
        hint: "Leave as default unless Voice Monkey instructs otherwise (HTTPS required)."
      },
      {
        name: "token",
        label: "Secret token",
        control_type: "password",
        optional: false,
        hint: "Voice Monkey Console → Settings → API Credentials. Workato stores it encrypted."
      },
      {
        name: "device_id",
        label: "Default Device ID",
        optional: false,
        hint: "Console → Devices (Monkeys) → copy the Device ID linked to your Amazon account/routine. Required by /announcement, /trigger, /flows."
      },
      {
        name: "acknowledge_live_trigger",
        label: "Acknowledge live device test",
        type: "string",
        control_type: "select",
        optional: false,
        pick_list: [
          ["I agree that testing the connection will immediately ring my Alexa device", "agree"]
        ],
        hint: "Required to proceed. The connection test sends a bell chime (Bell 2) to your Default Device via /announcement."
      }
    ],

    authorization: {
      type: "custom_auth",
      credentials: lambda do |connection|
        headers("Authorization": connection["token"])
      end
    },

    base_uri: lambda do |connection|
      connection["api_base"].to_s.gsub(%r{\/+$}, "")
    end
  },

  # =========================
  # CONNECTION TEST
  # =========================
  test: lambda do |connection|
    post("/announcement")
      .params(token: connection["token"])
      .payload(
        device: connection["device_id"],
        chime:  "soundbank://soundlibrary/alarms/beeps_and_bloops/bell_02"
      )
      .request_format_www_form_urlencoded
  end,

  # =========================
  # OBJECT DEFINITIONS
  # =========================
  object_definitions: {
    api_response: {
      fields: lambda do
        [
          {
            name: "status",
            type: "string"
          },
          {
            name: "message",
            type: "string"
          },
          {
            name: "data",
            type: "object",
            properties: []
          }
        ]
      end
    },

    announcement_params: {
      fields: lambda do
        [
          # ---- Basic (no section until language) ----
          {
            name: "device",
            label: "Device ID (override)",
            sticky: true,
            hint: "Optional. Leave blank to use the connection’s Default Device ID."
          },
          {
            name: "text",
            label: "Text (TTS or SSML)",
            type: "string",
            control_type: "text-area",
            hint: "Optional text for Alexa to speak. SSML allowed."
          },
          {
            name: "voice",
            label: "Voice",
            control_type: "select",
            pick_list: "voice_picklist",
            hint: "Choose a voice (or leave Alexa default)."
          },
          {
            name: "language",
            label: "Language",
            control_type: "select",
            pick_list: "language_picklist",
            hint: "Friendly names shown; we send the correct BCP-47 code to the API."
          },

          # ---- Audio group ----
          {
            name: "audio",
            label: "Add audio",
            type: "object",
            control_type: "object",
            properties: [
              {
                name: "chime",
                label: "Chime (Soundbank)",
                control_type: "select",
                pick_list: "chime_picklist",
                optional: true,
                hint: "Optional short Alexa sound to play before/without TTS."
              },
              {
                name: "file",
                label: "Audio File URL (HTTPS)",
                hint: "Direct HTTPS audio to play.",
                control_type: "url"
              },
              {
                name: "background_file",
                label: "Background Audio File URL (HTTPS)",
                hint: "Mix under TTS if supported.",
                control_type: "url"
              }
            ]
          },

          # ---- Website group ----
          {
            name: "website",
            label: "Open a website",
            type: "object",
            control_type: "object",
            properties: [
              {
                name: "url",
                label: "Website URL (HTTPS)",
                hint: "Show a website on Echo Show.",
                control_type: "url"
              },
              {
                name: "remove_background",
                label: "Remove background image",
                type: "boolean",
                control_type: "checkbox"
              }
            ]
          },

          # ---- Image group ----
          {
            name: "image",
            label: "Send an image",
            type: "object",
            control_type: "object",
            properties: [
              {
                name: "url",
                label: "Image URL (HTTPS)",
                hint: "Optional image to display.",
                control_type: "url"
              },
              {
                name: "width",
                label: "Image width (px)",
                type: "integer"
              },
              {
                name: "height",
                label: "Image height (px)",
                type: "integer"
              },
              {
                name: "scaling",
                label: "Scaling",
                control_type: "select",
                pick_list: "media_scaling_picklist"
              },
              {
                name: "align",
                label: "Align",
                control_type: "select",
                pick_list: "media_align_picklist"
              },
              {
                name: "radius",
                label: "Border radius (px)",
                type: "integer"
              }
            ]
          },

          # ---- Video group ----
          {
            name: "video",
            label: "Send a video",
            type: "object",
            control_type: "object",
            properties: [
              {
                name: "url",
                label: "Video URL (HTTPS)",
                control_type: "url"
              },
              {
                name: "repeat",
                label: "Repeat count",
                type: "integer"
              }
            ]
          },

          # ---- Echo Dot with Clock group ----
          {
            name: "clock_display",
            label: "\"Echo Dot with Clock\" display",
            type: "object",
            control_type: "object",
            properties: [
              {
                name: "text",
                label: "Display text",
                hint: "Short text string for LED display devices (Echo Dot with Clock)."
              }
            ]
          },

          # ---- Variables ----
          {
            name: "variables",
            label: "Variables",
            type: "array",
            of: "object",
            hint: "Optional key/value pairs. Each becomes var-<name>=<value> in the request.",
            properties: [
              {
                name: "name",
                label: "Name (without 'var-')"
              },
              {
                name: "value",
                label: "Value"
              }
            ]
          }
        ]
      end
    }
  },

  # =========================
  # METHODS (helpers)
  # =========================
  methods: {
    is_blank: lambda do |v|
      v.nil? || (v.is_a?(String) && v.strip.empty?)
    end,

    compact_hash: lambda do |h|
      (h || {}).reject { |_k, v| v.nil? || (v.is_a?(String) && v.strip.empty?) }
    end,

    resolve_device: lambda do |input, connection|
      d = (input && input["device"]).to_s.strip
      d = connection["device_id"].to_s if d.empty?
      d
    end,

    apply_variables!: lambda do |params, variables_array|
      Array(variables_array).each do |kv|
        n = (kv["name"] || "").to_s.strip
        next if n.empty?
        params["var-#{n}"] = kv["value"]
      end
      params
    end,

    flatten_params: lambda do |input|
      params = {}

      # top-level simple fields
      ["text", "voice", "language"].each do |k|
        v = input[k]
        if v.is_a?(String)
          params[k] = v.strip unless v.strip.empty?
        elsif !v.nil?
          params[k] = v
        end
      end

      # audio group
      if (a = input["audio"]).is_a?(Hash)
        params["chime"]            = a["chime"]           unless a["chime"].to_s.strip.empty?
        params["audio"]            = a["file"]            unless a["file"].to_s.strip.empty?
        params["background_audio"] = a["background_file"] unless a["background_file"].to_s.strip.empty?
      end

      # website group
      if (w = input["website"]).is_a?(Hash)
        params["website"] = w["url"] unless w["url"].to_s.strip.empty?
        params["no_bg"]   = true if w["remove_background"] == true
      end

      # image group
      if (img = input["image"]).is_a?(Hash)
        params["image"]         = img["url"]    unless img["url"].to_s.strip.empty?
        params["media_width"]   = img["width"]  unless img["width"].nil?
        params["media_height"]  = img["height"] unless img["height"].nil?
        params["media_scaling"] = img["scaling"] unless img["scaling"].to_s.strip.empty?
        params["media_align"]   = img["align"]   unless img["align"].to_s.strip.empty?
        params["media_radius"]  = img["radius"]  unless img["radius"].nil?
      end

      # video group
      if (v = input["video"]).is_a?(Hash)
        params["video"]        = v["url"]    unless v["url"].to_s.strip.empty?
        params["video_repeat"] = v["repeat"] unless v["repeat"].nil?
      end

      # clock display
      if (cd = input["clock_display"]).is_a?(Hash)
        params["display_text"] = cd["text"] unless cd["text"].to_s.strip.empty?
      end

      # variables
      Array(input["variables"]).each do |kv|
        n = (kv["name"] || "").to_s.strip
        next if n.empty?
        params["var-#{n}"] = kv["value"]
      end

      params
    end,

    normalize_api_response: lambda do |resp|
      if resp.is_a?(Hash)
        status  = (resp["status"] || "ok").to_s
        message = (resp["message"] || "Announcement queued").to_s
        data    = resp.dup
        data.delete("status")
        data.delete("message")
        {
          "status" => status,
          "message" => message,
          "data" => data
        }
      else
        {
          "status" => "ok",
          "message" => "Announcement queued",
          "data" => { "raw" => resp }
        }
      end
    end,

    # POSitional wrapper to avoid keyword-arg parsing issues in call()
    # Usage: call(:vm_request, :post, "/announcement", {}, params, connection)
    vm_request: lambda do |http_method, path, query, body, connection|
      query ||= {}
      body  ||= {}
      q = query.merge(token: connection["token"])

      case http_method.to_s.downcase.to_sym
      when :get
        get(path).params(q)
      when :delete
        delete(path).params(q)
      when :put
        put(path).params(q).payload(body).request_format_www_form_urlencoded
      when :patch
        patch(path).params(q).payload(body).request_format_www_form_urlencoded
      else # :post
        post(path).params(q).payload(body).request_format_www_form_urlencoded
      end
    end
  },

  # =========================
  # ACTIONS
  # =========================
  actions: {
    make_announcement: {
      title: "Make announcement",
      subtitle: "Speak text or play media on a device",
      description: "Make announcement to selected device using Voice Monkey’s /announcement endpoint.",

      input_fields: lambda do |object_definitions|
        object_definitions["announcement_params"]
      end,

      execute: lambda do |connection, input|
        device = call(:resolve_device, input, connection)
        error("Device ID is required (connection default or override).") if call(:is_blank, device)

        params = call(:flatten_params, input)
        params["device"] = device

        resp = call(:vm_request, :post, "/announcement", {}, call(:compact_hash, params), connection)
        { json: call(:normalize_api_response, resp) }

      rescue StandardError => e
        status = e.respond_to?(:response_status) ? e.response_status : nil
        if %w[401 403].include?(status.to_s)
          error("[Voice Monkey] Unauthorized (HTTP #{status}). Check your Secret token.")
        end
        body = e.respond_to?(:response_body) ? e.response_body : e.to_s
        {
          json: {
            "status" => "error",
            "message" => "HTTP #{status}",
            "data" => { "body" => body }
          }
        }
      end,

      output_fields: lambda do |object_definitions|
        [
          {
            name: "json",
            type: "object",
            properties: object_definitions["api_response"]
          }
        ]
      end,

      sample_output: lambda do
        {
          "json" => {
            "status" => "ok",
            "message" => "Announcement queued",
            "data" => {}
          }
        }
      end
    }
  },

  # =========================
  # PICK LISTS
  # =========================
  pick_lists: {
    voice_picklist: lambda do
      [
        ["Alexa (default)", nil],
        ["English Australian (F) – Nicole", "Nicole"],
        ["English Australian (M) – Russell", "Russell"],
        ["English British (F) – Amy", "Amy"],
        ["English British (F) – Emma", "Emma"],
        ["English British (M) – Brian", "Brian"],
        ["English Indian (F) – Raveena", "Raveena"],
        ["Hindi (F) – Aditi", "Aditi"],
        ["English US (F) – Ivy", "Ivy"],
        ["English US (F) – Joanna", "Joanna"],
        ["English US (F) – Kendra", "Kendra"],
        ["English US (F) – Kimberly", "Kimberly"],
        ["English US (F) – Salli", "Salli"],
        ["English US (M) – Joey", "Joey"],
        ["English US (M) – Justin", "Justin"],
        ["English US (M) – Matthew", "Matthew"],
        ["English Welsh (M) – Geraint", "Geraint"],
        ["French (F) – Céline", "Celine"],
        ["French (F) – Léa", "Lea"],
        ["French (M) – Mathieu", "Mathieu"],
        ["French Canadian (F) – Chantal", "Chantal"],
        ["German (F) – Marlene", "Marlene"],
        ["German (F) – Vicki", "Vicki"],
        ["German (M) – Hans", "Hans"],
        ["Italian (F) – Bianca", "Bianca"],
        ["Italian (F) – Carla", "Carla"],
        ["Italian (M) – Giorgio", "Giorgio"],
        ["Japanese (M) – Takumi", "Takumi"],
        ["Japanese (F) – Mizuki", "Mizuki"],
        ["Portuguese Brazilian (F) – Camila", "Camila"],
        ["Portuguese Brazilian (F) – Vitória", "Vitoria"],
        ["Portuguese Brazilian (M) – Ricardo", "Ricardo"],
        ["Spanish European (F) – Conchita", "Conchita"],
        ["Spanish European (F) – Lucia", "Lucia"],
        ["Spanish European (M) – Enrique", "Enrique"],
        ["Spanish Mexican (F) – Mia", "Mia"],
        ["Spanish US (F) – Penélope", "Penelope"],
        ["Spanish US (F) – Lupe", "Lupe"]
      ]
    end,

    language_picklist: lambda do
      [
        ["Default", nil],
        ["German (Germany)", "de-DE"],
        ["English (Australia)", "en-AU"],
        ["English (Canada)", "en-CA"],
        ["English (United Kingdom)", "en-GB"],
        ["English (India)", "en-IN"],
        ["English (United States)", "en-US"],
        ["Spanish (Spain)", "es-ES"],
        ["Spanish (Mexico)", "es-MX"],
        ["Spanish (United States)", "es-US"],
        ["French (Canada)", "fr-CA"],
        ["French (France)", "fr-FR"],
        ["Hindi (India)", "hi-IN"],
        ["Italian (Italy)", "it-IT"],
        ["Japanese (Japan)", "ja-JP"],
        ["Portuguese (Brazil)", "pt-BR"]
      ]
    end,

    chime_picklist: lambda do
      [
        ["None", nil],
        ["Air Horn 1", "soundbank://soundlibrary/alarms/air_horns/air_horn_01"],
        ["Boing 1", "soundbank://soundlibrary/musical/amzn_sfx_boing_short_01"],
        ["Bell 1", "soundbank://soundlibrary/alarms/beeps_and_bloops/bell_01"],
        ["Bell 2", "soundbank://soundlibrary/alarms/beeps_and_bloops/bell_02"],
        ["Bell 3", "soundbank://soundlibrary/alarms/beeps_and_bloops/bell_03"],
        ["Buzzer 1", "soundbank://soundlibrary/alarms/buzzers/buzzer_01"],
        ["Buzzer 2", "soundbank://soundlibrary/alarms/buzzers/buzzer_02"],
        ["Chimes", "soundbank://soundlibrary/musical/chimes/chimes_01"],
        ["Ding 1", "soundbank://soundlibrary/alarms/dings/ding_01"],
        ["Ding 2", "soundbank://soundlibrary/alarms/dings/ding_02"],
        ["Doorbell 1", "soundbank://soundlibrary/home/amzn_sfx_doorbell_chime_01"],
        ["Doorbell 2", "soundbank://soundlibrary/home/amzn_sfx_doorbell_chime_02"],
        ["Electronic Beep 1", "soundbank://soundlibrary/scifi/amzn_sfx_electronic_beep_01"],
        ["Electronic Beep 2", "soundbank://soundlibrary/scifi/amzn_sfx_electronic_beep_02"],
        ["Electronic Beep 3", "soundbank://soundlibrary/scifi/amzn_sfx_electronic_beep_03"],
        ["Intro 1", "soundbank://soundlibrary/musical/amzn_sfx_intro_01"],
        ["Siren 1", "soundbank://soundlibrary/alarms/sirens/siren_01"],
        ["Siren 2", "soundbank://soundlibrary/alarms/sirens/siren_02"],
        ["Tone 1", "soundbank://soundlibrary/musical/amzn_sfx_tone_01"],
        ["Tone 2", "soundbank://soundlibrary/musical/amzn_sfx_tone_02"],
        ["Tone 3", "soundbank://soundlibrary/musical/amzn_sfx_tone_03"],
        ["Woosh", "soundbank://soundlibrary/musical/amzn_sfx_woosh_01"]
      ]
    end,

    media_scaling_picklist: lambda do
      [
        ["Contain (keep aspect)", "contain"],
        ["Cover (fill area)",     "cover"],
        ["Stretch",               "stretch"]
      ]
    end,

    media_align_picklist: lambda do
      [
        ["Center", "center"],
        ["Top",    "top"],
        ["Bottom", "bottom"],
        ["Left",   "left"],
        ["Right",  "right"]
      ]
    end
  }
}