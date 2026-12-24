module Berth
  module Commands
    # `berth update`: ReleaseKit's releasekit-update, whose words, help and
    # exit status are its own, then every site app rebuilt from the new
    # template.
    module Update
      extend self

      # The word the forwarder calls the CLI back with once the update has
      # ended; left out of the help, as no one types it.
      AFTER = "after-update"

      def run(words : Array(String)) : Int32
        Forwarder.update(words, record_stamp)
      end

      # `before` is the install record's stamp before the update. One that
      # changed nothing (up to date, a preview, help) says nothing.
      def after(before : String) : Int32
        return ExitCode::OK if record_stamp == before
        if no_sites?
          STDERR.puts "berth: the config has no sites, so there are no site apps to rebuild."
          return ExitCode::OK
        end
        begin
          SiteBuild.require_signing_env
        rescue error : SigningNotConfigured
          STDERR.puts "berth: installed, but site apps were not rebuilt: signing them needs the Berth release " \
                      "identity from 1Password, named by #{SiteBuild::ACCOUNT_VARIABLE} and #{SiteBuild::ITEM_VARIABLE}."
          error.details.each { |line| STDERR.puts line }
          STDERR.puts "Set them in your shell profile, then run `berth sites build --all`."
          return ExitCode::OK
        end

        STDERR.puts "\nRebuilding every site app from the new template (berth sites build --all)"
        Build.run(["--all"])
      rescue error : Error
        # The update exits with the install's status, so only this says it.
        STDERR.puts "berth: installed, but site apps were not rebuilt: #{error.message}"
        error.details.each { |line| STDERR.puts line }
        STDERR.puts "Run `berth sites build --all` to rebuild them."
        error.exit_code
      end

      private def record_stamp : String
        File.info?(Paths.installed_manifest.to_s).try(&.modification_time.to_unix_ns.to_s) || ""
      end

      # An unreadable config is left to the build, which explains it.
      private def no_sites? : Bool
        Config::Store.model.sites.empty?
      rescue Error
        false
      end
    end
  end
end
