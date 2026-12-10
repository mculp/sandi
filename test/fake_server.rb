# frozen_string_literal: true

require "json"
require "socket"

# Null object for an unstarted local fake server: points at an unused port so calls fail rather than reach the network.
class NullServer
  def initialize(path) = @path = path

  def url = "http://127.0.0.1:1#{path}"
  def stop = nil

  private

  attr_reader :path
end

# OpenRouter on localhost: a server that keeps every request, so a test can see what sandi asked and how it asked. It
# answers each with the next status the test gave, or with 200 and a reply, which is the next one the test gave or else
# what the subclass makes up.
class FakeServer
  Request = Data.define(:authorization, :body)

  attr_reader :requests

  def initialize(statuses: [], replies: [], &handler)
    @statuses, @replies, @handler, @requests = statuses.dup, replies.dup, handler, []
    @server = build_server
    @thread = build_thread
  end

  def url = "http://127.0.0.1:#{server.local_address.ip_port}#{self.class::PATH}"

  def stop
    thread.kill
    server.close
  end

  private

  attr_reader :statuses, :replies, :handler, :server, :thread

  def build_server = TCPServer.new("127.0.0.1", 0)
  def build_thread = Thread.new { loop { with_client(server.accept) { |client| record_request(client); respond(client) } } }
  def build_request(authorization:, body:) = Request.new(authorization, body)

  def with_client(client)
    yield client
  ensure
    client.close
  end

  def record_request(client)
    head = client.gets("\r\n\r\n")
    requests << build_request(authorization: authorization(head), body: read_body(client: client, head: head))
  end

  def respond(client)
    status = statuses.shift || 200
    status == 200 ? send_response(client: client, status: 200, payload: answer(requests.last.body)) : reply_error(client: client, status: status)
  end

  def authorization(head) = head[/^authorization: (.*)\r$/i, 1]
  def read_body(client:, head:) = JSON.parse(client.read(head[/^content-length: (\d+)/i, 1].to_i))
  def answer(body) = replies.empty? ? made_up(body) : replies.shift
  def reply_error(client:, status:) = send_response(client: client, status: status, payload: {"error" => {"message" => "no", "code" => status}})

  def send_response(client:, status:, payload:)
    body = JSON.generate(payload)
    client.write("HTTP/1.1 #{status} Fake\r\nContent-Type: application/json\r\nContent-Length: #{body.bytesize}\r\n" \
                 "Connection: close\r\n\r\n#{body}")
  end
end
