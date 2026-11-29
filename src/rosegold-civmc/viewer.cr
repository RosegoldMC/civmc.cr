require "../rosegold-civmc"
require "rosegold-viewer"

module Rosegold::CivMC
  class Bot
    @viewer : RosegoldViewer::Host?

    # Starts a loopback-only, read-only browser viewer for a human and returns
    # its URL, or nil if the listener did not start. *port* nil lets the OS choose
    # one; otherwise it must be 1 to 65535. Invalid arguments or an
    # invalid `ROSEGOLD_VIEWER_SECRET` raise `ArgumentError`. The pairing secret
    # authorizes the whole world feed and belongs to the operator: it comes from
    # `ROSEGOLD_VIEWER_SECRET` (64 lowercase hex characters) or, when that is
    # unset, is generated and printed with the URL only to an interactive
    # terminal; with no terminal and no variable nothing is shown and nobody can
    # pair, so set the variable. Scripts must not read that variable or act on what the viewer
    # shows. Call this and `#stop_viewer` on the bot's scheduler thread, and
    # call `#stop_viewer` before starting again.
    def start_viewer(port : Int32? = nil, textures : RosegoldViewer::Textures = :vanilla) : String?
      raise "Viewer already started; call stop_viewer first" if @viewer
      secret = ENV["ROSEGOLD_VIEWER_SECRET"]?
      if secret && !secret.matches?(/\A[0-9a-f]{64}\z/)
        raise ArgumentError.new("ROSEGOLD_VIEWER_SECRET must be 64 lowercase hexadecimal characters")
      end
      host = RosegoldViewer::Host.new(port: port, secret: secret, textures: textures)
      host.bind(@bot)
      pairing = host.enable
      unless pairing
        host.disable
        return
      end
      @viewer = host
      if secret.nil? && STDOUT.tty?
        STDOUT.puts "Viewer: #{pairing.url}"
        STDOUT.puts "Viewer secret: #{pairing.secret}"
      end
      pairing.url
    end

    # Stops the human viewer without exposing its host or feed.
    def stop_viewer : Nil
      @viewer.try(&.disable)
    ensure
      @viewer = nil
    end
  end
end
