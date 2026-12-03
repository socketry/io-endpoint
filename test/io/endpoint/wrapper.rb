# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2023-2025, by Samuel Williams.

require "io/endpoint/wrapper"
require "io/endpoint/host_endpoint"
require "io/endpoint/shared_endpoint"

describe IO::Endpoint::Wrapper do
	it "implements a default schedule method" do
		queue = ::Thread::Queue.new
		
		subject.new.schedule do
			queue << :scheduled
		end
		
		expect(queue.pop).to be == :scheduled
	end
	
	with "#socket_bind" do
		let(:specification) {["localhost", 0, nil, ::Socket::SOCK_STREAM]}
		
		# A wrapper that records what it was given and sets an option the default
		# wrapper does not know about.
		let(:wrapper) do
			Class.new(IO::Endpoint::Wrapper) do
				attr_reader :bound_sockets
				
				def initialize
					super
					@bound_sockets = []
				end
				
				def socket_bind(socket, local_address)
					@bound_sockets << socket
					socket.setsockopt(::Socket::SOL_SOCKET, ::Socket::SO_KEEPALIVE, 1)
					super
				end
			end.new
		end
		
		it "is called once for each listening socket" do
			sockets = IO::Endpoint::HostEndpoint.new(specification, wrapper: wrapper).bind
			
			begin
				expect(sockets).not.to be(:empty?)
				expect(wrapper.bound_sockets.size).to be == sockets.size
				
				sockets.each do |socket|
					# `super` still bound it:
					expect(socket.local_address.ip_port).not.to be == 0
					
					# ... and what the subclass set survived:
					expect(socket.getsockopt(::Socket::SOL_SOCKET, ::Socket::SO_KEEPALIVE).bool).to be == true
				end
			ensure
				sockets.each(&:close)
			end
		end
		
		# `connect` binds a local address too, which is not a listening socket.
		it "is not called when connecting" do
			server = IO::Endpoint::HostEndpoint.new(specification).bound
			
			begin
				port = server.sockets.first.local_address.ip_port
				client = IO::Endpoint::HostEndpoint.new(
					["localhost", port, nil, ::Socket::SOCK_STREAM], wrapper: wrapper
				).connect
				
				begin
					expect(wrapper.bound_sockets).to be(:empty?)
				ensure
					client.close
				end
			ensure
				server.close
			end
		end
	end
end
