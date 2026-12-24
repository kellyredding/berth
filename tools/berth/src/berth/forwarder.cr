module Berth
  # `berth update` and `berth doctor` become ReleaseKit's forwarder, run by
  # /bin/bash (its README, "A program in another language"): it runs the
  # releasekit-update beside this program and exits with its status.
  module Forwarder
    extend self

    SCRIPT = {{ read_file("#{__DIR__}/../../../../vendor/ReleaseKit/scripts/update-forward.sh") }}

    # ReleaseKit's line for a /bin/bash that won't start, ending in its newline.
    NO_BASH = {{ read_file("#{__DIR__}/../../../../vendor/ReleaseKit/scripts/update-forward-no-bash.txt") }} % "Berth"

    # Once the helper has ended well, whatever CLI is at this program's path
    # by then, the new one after an install, rebuilds the site apps.
    AFTER_UPDATE = %q(rk_after_update() { [ "$1" != 0 ] || "$BERTH_UPDATE_PROGRAM" ) +
                   Commands::Update::AFTER + %q( "$BERTH_UPDATE_RECORD"; }) + "\n"

    # `record` is the install record's stamp before the update.
    def update(words : Array(String), record : String) : Int32
      hand_over(AFTER_UPDATE + SCRIPT, ["update", "Berth", program] + words, {
        "BERTH_UPDATE_PROGRAM" => program,
        "BERTH_UPDATE_RECORD"  => record,
        # install.app.sh leaves out its advice to rebuild the site apps.
        "BERTH_INSTALL_FROM_UPDATE" => "1",
      })
    end

    def doctor(words : Array(String)) : Int32
      hand_over(SCRIPT, ["doctor", "--own-checks", Commands::Doctor::OWN_CHECKS, "Berth", program,
                         "--apps-dir", Paths.template_app.parent.to_s] + words)
    end

    private def program : String
      Process.executable_path.not_nil!
    end

    private def hand_over(script : String, words : Array(String), env : Hash(String, String)? = nil) : Int32
      # Crystal ignores SIGPIPE as it starts, exec keeps that, and bash can't
      # set it back: the helper and its installer would err, not end.
      Signal::PIPE.reset
      Process.exec("/bin/bash", ["-c", script, "releasekit-forward"] + words, env: env)
    rescue IO::Error
      STDERR.print NO_BASH
      ExitCode::FAILED
    end
  end
end
