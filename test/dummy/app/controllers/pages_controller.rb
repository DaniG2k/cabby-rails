class PagesController < ActionController::Base
  def turbo
    render inline: "<%= turbo_stream_from 'room' %><%= cabby_signed_stream_name('plain-room') %>"
  end
end
