#!/usr/bin/env perl

use t::lib::Test;

use Devel::StatProfiler::Reader;

my $profile_file;
BEGIN { $profile_file = temp_profile_file(); }

use Devel::StatProfiler -file => $profile_file, -interval => 1000;
my ($foo, $l1, $l2, $l3);

{
    package X;

    $foo = sub {
        my $x; # some dummy statement
        main::take_sample(); BEGIN { $l1 = __LINE__ + 0 }
    };
}

sub Moo::bar {
    take_sample(); BEGIN { $l2 = __LINE__ + 0 }
}

sub foo {
    take_sample(); BEGIN { $l3 = __LINE__ + 0 }
}

sub ProfiledDestructor::DESTROY {
    take_sample();
}

sub run_closure {
    my $closure;
    {
        my $object = bless {}, 'ProfiledDestructor';
        $closure = sub {
            undef $closure;
            return defined $object;
        };
    }
    return $closure->();
}

foo();
Moo::bar();
$foo->();
run_closure();

Devel::StatProfiler::stop_profile();

my @samples = get_samples($profile_file);

eq_or_diff($samples[0][2], bless {
    line          => $l3,
    first_line    => $l3,
    file          => __FILE__,
    file_pretty   => __FILE__,
    package       => 'main',
    sub_name      => 'foo',
    fq_sub_name   => 'main::foo',
}, 'Devel::StatProfiler::StackFrame');
eq_or_diff($samples[1][2], bless {
    line          => $l2,
    first_line    => $l2,
    file          => __FILE__,
    file_pretty   => __FILE__,
    package       => 'Moo',
    sub_name      => 'bar',
    fq_sub_name   => 'Moo::bar',
}, 'Devel::StatProfiler::StackFrame');
eq_or_diff($samples[2][2], bless {
    line          => $l1,
    first_line    => $l1 - 1,
    file          => __FILE__,
    file_pretty   => __FILE__,
    package       => 'X',
    sub_name      => '__ANON__',
    fq_sub_name   => 'X::__ANON__',
}, 'Devel::StatProfiler::StackFrame');

my ($destructor_sample) = grep {
    $_->[2] && $_->[2]->fq_sub_name eq 'ProfiledDestructor::DESTROY'
} @samples;
my @destructor_subs = map { $_->fq_sub_name }
    grep { $_->isa('Devel::StatProfiler::StackFrame') } @{ $destructor_sample || [] };
is_deeply(\@destructor_subs,
    [qw(Time::HiRes::usleep t::lib::Test::take_sample ProfiledDestructor::DESTROY main::run_closure)],
    'samples the destructor and its caller while the closure is being freed');

done_testing();
