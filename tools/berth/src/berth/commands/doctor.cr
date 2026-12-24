module Berth
  module Commands
    # `berth doctor`: ReleaseKit's install check, through its forwarder, then
    # Berth's own checks of the config and each site's app, all reported rather
    # than stopping at the first.
    module Doctor
      extend self

      # The word the forwarder calls the CLI back with, then the status of
      # ReleaseKit's check; left out of the help, as no one types it.
      OWN_CHECKS = "doctor-own-checks"

      HELP = <<-TEXT
        berth doctor — check the install, the config and each site's app

        First the install, by its own check (`berth update --doctor` runs it
        alone): the install record, and the CLI, its update helper and the
        template ~/.berth/template/Berth.app against it, each one's signature
        and signer included.

        Then the config: its path, where its symlink resolves, whether it is a
        file or the built-in starter, and whether it is valid JSON and a valid
        config, with its warnings; and, in an install, that Launch Services
        does not know the template, and whether the script that signs site
        apps is there.

        Then, for each site, its app at ~/Applications/NAME.app: whether it is
        built and names this site, whether it was built from the installed
        template (else rebuild with `berth sites build --all`), whether it is
        signed by Berth Release Signing, whether Launch Services knows it (and
        any other copy registered under its bundle identifier), and whether it
        is running. Exits 1 when a check fails. For JSON, ask `berth status
        --json` and `berth config validate --json`.
        TEXT

      enum Level
        Ok
        Info
        Warn
        Fail

        def marker : String
          case self
          in .ok?   then "ok  "
          in .info? then "info"
          in .warn? then "warn"
          in .fail? then "FAIL"
          end
        end
      end

      record Check, level : Level, name : String, detail : String

      def run(argv : Array(String)) : Int32
        args = Args.parse(argv)
        Support.help(args, HELP).try { |code| return code }
        args.at_most(0)
        if args.json?
          raise UsageError.new("doctor has no --json output; use `berth status --json` and `berth config validate --json`")
        end
        Forwarder.doctor
      end

      # Exits with `status`, ReleaseKit's check's, when that isn't 0.
      def own_checks(status : Int32) : Int32
        checks = [] of Check
        model = nil
        config_checks(checks) { |valid| model = valid }
        registrations = begin
          MacOS::LaunchServices.registrations
        rescue error : Error
          checks << Check.new(Level::Warn, "launch services", "could not read its registrations: #{error.message}")
          nil
        end
        installed = File.file?(Paths.installed_manifest.to_s)
        if installed
          registrations.try { |found| template_registered_checks(checks, found) }
          checks << sign_script_check
        end
        template_commit = installed ? MacOS::InfoPlist.new(Paths.template_app)["RKBuildCommit"] : nil
        model.try { |valid| SiteAppChecks.run(valid, checks, registrations, template_commit) }

        width = checks.max_of(&.name.size)
        STDOUT.puts
        checks.each do |check|
          STDOUT.puts tilde_home("#{check.level.marker}  #{check.name.ljust(width)}  #{check.detail}")
        end

        return status unless status == ExitCode::OK
        checks.any?(&.level.fail?) ? ExitCode::FAILED : ExitCode::OK
      end

      private def tilde_home(line : String) : String
        home = ENV["HOME"]?
        return line unless home && home.starts_with?('/')
        homes = [home]
        homes << File.realpath(home) if Dir.exists?(home)
        homes = homes.map(&.rstrip('/')).reject(&.empty?).sort_by { |path| -path.size }
        # An empty alternation would match everywhere, as with HOME=/.
        return line if homes.empty?
        paths = homes.map { |path| Regex.escape(path) }.join('|')
        # Not after what may end a folder's name: a backup's copy of HOME isn't HOME.
        line.gsub(/(?<![\p{L}\p{M}\p{N}._~\/)-])(?:#{paths})(?=\/|$|[\n,;:)'"])/, "~")
      end

      # The template, or anything install.sh stages beside it, which must never
      # open or be offered links.
      private def template_registered_checks(checks : Array(Check),
                                             registrations : Array(MacOS::LaunchServices::Registration)) : Nil
        name = "template registered"
        dir = Paths.template_app.parent.to_s
        dirs = [dir]
        dirs << File.realpath(dir) if Dir.exists?(dir)
        paths = registrations.map(&.path).select { |path| dirs.any? { |place| path.starts_with?("#{place}/") } }.uniq
        if paths.empty?
          checks << Check.new(Level::Ok, name, "no: Launch Services does not know the template")
        end
        paths.each do |path|
          checks << Check.new(Level::Warn, name,
            "Launch Services knows the template at #{path}, which must never open or be offered links; " \
            "`lsregister -u #{path}` unregisters it, as the next install does")
        end
      end

      private def sign_script_check : Check
        script = Paths.installed_sign_script
        if File.file?(script.to_s) && File::Info.executable?(script.to_s)
          Check.new(Level::Ok, "sign script", script.to_s)
        else
          Check.new(Level::Fail, "sign script",
            "#{script} is missing; `berth sites build --sign op` needs it, and `berth update` installs it again")
        end
      end

      private def config_checks(checks : Array(Check), & : Config::Model ->) : Nil
        path = Paths.config_file
        begin
          loaded = Config::Store.load(path)
          resolved = loaded.resolved_path
          detail = path.to_s
          detail += " -> #{resolved}" if resolved && resolved != path.expand
          detail += " (missing: using the built-in starter)" if loaded.source.starter?
          checks << Check.new(Level::Ok, "config path", detail)

          result = loaded.validate
          if model = result.model
            yield model
            sites = model.sites.map(&.id)
            checks << Check.new(Level::Ok, "config",
              "valid: #{sites.size} site#{sites.size == 1 ? "" : "s"}#{sites.empty? ? "" : " (#{sites.join(", ")})"}")
          else
            checks << Check.new(Level::Fail, "config", "invalid: #{result.errors.join("; ")}")
          end
          result.warnings.each { |warning| checks << Check.new(Level::Warn, "config", warning) }
        rescue error : InvalidConfig
          checks << Check.new(Level::Fail, "config", "invalid: #{error.errors.join("; ")}")
        rescue error : Error
          checks << Check.new(Level::Fail, "config path", error.message || "unreadable")
        end
      end
    end
  end
end
