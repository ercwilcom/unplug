#!/usr/bin/perl
# This gate takes the machine's gate lock (~/.claude/skills/claudette/gate-lock.pl). The keeper
# looks for this file: without it this gate counts as unlocked, and waits for itself.
use strict;
use warnings;
my $keeper = "$ENV{HOME}/.claude/skills/claudette/gate-lock.pl";
exec 'perl', $keeper, @ARGV or die "gate lock: $keeper: $!\n";
