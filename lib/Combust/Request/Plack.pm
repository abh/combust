package Combust::Request::Plack;
use Moose;
use MooseX::NonMoose;
use Plack::Request;
use Hash::MultiValue;
use Combust::Request::URI;
use Combust::Util qw(utf8_safe);
extends 'Plack::Request';

has 'response' => (
    is         => 'ro',
    isa        => 'Plack::Response',
    lazy_build => 1,
    handles    => {
        content_type => 'content_type',
        header_out   => 'header',
        status       => 'status',
    },
);

sub _build_response {
    shift->new_response;
}

has 'site' => (
    is       => 'rw',
    isa      => 'Combust::Site',
    required => 0,
);

has 'notes_container' => (
    traits  => ['Hash'],
    is      => 'ro',
    isa     => 'HashRef[Any]',
    default => sub {
        my $self = shift;
        return do { $self->env->{'combust.notes'} ||= {} }
    },
    handles => {notes => 'accessor',},
);

# A body the parser can't read (for example a truncated multipart
# upload) is the client's fault: answer 400 instead of letting the
# parser's exception become a 500.
#
# Only the first read dies. The body is then recorded as empty, so the
# 400 error page can read parameters (a signed-in page's navigation
# does) without dying again outside any handler.
around '_parse_request_body' => sub {
    my ($orig, $self, @args) = @_;
    eval { $self->$orig(@args); 1 } and return;
    warn "invalid request body: $@";
    $self->env->{'plack.request.body_parameters'} = [];
    $self->env->{'plack.request.upload'}          = Hash::MultiValue->new;
    die "400\n";
};

sub remote_ip {
    shift->address;
}

sub req_param {
    my ($self, $param) = (shift, shift);
    $self->args->{$param} = shift if @_;

    # scalar: a missing parameter is undef, not an empty list, so
    # (key => $req->req_param('x'), ...) keeps its pairs aligned.
    return scalar utf8_safe($self->parameters->{$param});
}

sub args {
    my $self = shift;
    return wantarray ? %{$self->query_parameters} : $self->env->{QUERY_STRING};
}

# Plack::Request returns a regular URI object; in the past
# Combust::Request would return the path (similar to
# Apache::Request->uri), so we do a bit of craziness to emulate that.
sub uri {
    my $self = shift;
    if (@_) {

        # compatibility with old combust
        $self->path(@_);
    }
    my $uri = $self->SUPER::uri;
    $uri = Combust::Request::URI->new($uri->as_string, $self->path);
    return $uri;
}

sub path {
    my $self = shift;
    if (@_) {
        $self->env->{PATH_INFO} = shift;
    }
    return $self->SUPER::path;
}

sub request_url {
    shift->uri->as_string;
}

sub req_params {
    shift->parameters;
}

sub hostname {
    shift->uri->host;
}

sub header_in {
    shift->header(@_);
}

sub method {
    lc shift->env->{REQUEST_METHOD};
}

sub update_mtime {
    my $self = shift;
    my $old  = $self->{_mtime} || 0;
    my $new  = shift           || time;
    $self->{_mtime} = $new if $new > $old;
    $self->{_mtime};
}

sub modified_time {
    my $self = shift;
    return $self->{_mtime};
}

sub send_http_header {

    # noop
}

sub dir_config {
    warn "dir_config [$_[1]] called";
    return ();
}

sub get_cookie {
    my ($self, $name) = @_;
    $self->cookies->{$name};
}

sub set_cookie {
    my ($self, $name, $value, $args) = @_;

    $self->response->cookies->{$name} = {
        value  => $value,
        domain => $args->{domain},
        (   $args->{expires}
            ? (expires => $args->{expires})
            : ()
        ),
        path => $args->{path},
    };

}

sub is_main {1}

1;
