--!strict
-- Living Leonida: the crew's text conversations. Write yours between the two
-- marks below, save, and the game picks them up right away.
--
--   === chat_name            starts a chat; every chat needs its own name
--   from: cal                who it's from: andrea brian cal drequan felipe karim
--                            lori mandy nicole niko pete raul vicki
--
--   A plain line             a text from them, one text per line
--   > Something you say      a reply you can pick (up to 3 in a row)
--       What they say back   indented under a reply: only if you picked it
--       > And so on          replies can go inside replies, as deep as you like
--   Back at the left         said whichever reply you picked
--
-- Optional lines under "from:"
--   bond: friend             only from this level: acquaintance, associate, friend,
--                            close friend, family
--   when: heist              only after this happened with them there:
--                              heist   you held someone up and got away with money
--                              hurt    they went down with you (they text once they're out)
--                              dance   they danced with you
--                              drink   you gave them a drink
--                            two or more is fine: "when: dance, drink" is either one
--   for: lucia               only comes when you're playing Lucia. Without it a chat is
--                            for Jason; "for: either" is whoever has the phone
--   hangout: yes             can come again, but only once they've sent all their other
--                            hangout chats. Without it a chat only ever comes once
--   hours: 18-23             only between these hours in the game
--   after: other_chat        only once that chat is finished
--   needs: some_word         only if a chat has set that word with [remember some_word]
--   unless: some_word        only if none has
--
-- Between texts, on a line of their own
--   [bond +3]                you get closer (or [bond -3])
--   [remember some_word]     for needs: and unless: in other chats
--   [wait 10 min]            a pause before the next text, in real time (s, min or hours)
--   [pickup]                 they wait for you nearby, marked on your map. Put it after
--                            the text that says so ("I'll send you the location").
--                            If it can't be done then, they ask you to call instead
--
-- # starts a note to yourself. A chat only comes when that person isn't with you, and
-- is never sent twice unless it's a hangout. Ones with "when:" come a few minutes after you part ways; the
-- rest come on their own, one at a time, 25 to 45 minutes apart. To try one now, put its name on the "test:"
-- line and save: it starts a few seconds later. Empty the line again when you're done.

return [==[

test:

# Out of nowhere ------------------------------------------------------------------

=== cal_helicopter
from: cal

You hear that helicopter last night?
> What helicopter?
    The one over my house. Forty minutes.
    Wrote the number down.
    > Go to sleep Cal.
        That's what they want.
    > What was the number?
        Not over text.
> Yeah I heard it.
    [bond +3]
    Thank you. Everybody says I'm nuts.
    > You are nuts.
        Still right though.
    > Who's everybody?
        Brian.
Anyway. Beer at the Anchor if you're around.

=== cal_beers
from: cal
hangout: yes

Hey man, what's up wanna come to the rusty and have a few beers??
> Sure bud, I'll be over in a bit
   sounds good man I'll be here 

> Can't right now, pretty busy with some things
   ok.
   Just be safe alright? Don't wanna see you guys on the news again

=== cal_hangout_01
from: cal
hangout: yes

Hey buddy, you down to get drunk and throw some beer bottles off the buildings in Vice?
> lol sounds like a plan
   great, just call me over when you're there.
   or come pick me up at the Rusty Anchor.
> Half of VC already hates my guts, I think I'll pass on that 
   true haha.
   Well hit me up when you wanna chill man, I'll be here. 


=== cal_hangout_02
from: cal
hangout: yes

yo you busy?
> Nah what's up
   nothing man, bored as hell
   wanna grab a drink?
   > Alright, I'll come get you
      sweet, sending you where I'm at
      [pickup]
   > Meet me here
      ok call me when you're ready
   > You buying?
      I got the last ones
      but yeah fine, just call me over
> Kinda yeah
   all good, hit me up later

=== cal_hangout_03
from: cal
hangout: yes

wanna go out on the water today?
> Hell yeah
   nice, I'll grab some beers
   you're driving though
   > Ok I'll pick you up
      cool, here's where I am
      [pickup]
   > Meet me at the water
      alright, call me when you get there
> Whose boat?
   we'll figure that out when we get there
   > lol I'm coming to get you
      knew you would
      I'll send you the location
      [pickup]
   > I'll find one, meet me there
      nice, call me when you got it
   > Not today man
      fair enough

=== cal_late_night
from: cal
hangout: yes
hours: 23-4

you up?
> Yeah can't sleep
   same
   been on the scanner all night, you guys are pretty popular
   > What are they saying?
      nothing good haha
      maybe stay in tonight
   > Wanna go for a drive?
      yeah alright
      > I'll come get you
         gimme a sec, I'll send you the location
         [pickup]
      > Come to me
         ok call me when you're ready
> I am now
   shit my bad
   go back to bed

=== cal_food
from: cal
hangout: yes

you eat yet?
> No, starving
   me too
   come get me, I'll buy
   > You'll buy?
      don't make it weird
   > Be there in 10
      hurry up man
> Yeah just did
   damn ok
   guess it's beer for dinner then

=== cal_hangout_04
from: cal
hangout: yes

dude I haven't left the house in like 3 days
> That's not good man
   I know
   get me out of here
   > Get dressed, I'm coming to get you
      I'm dressed
      gonna start walking, I'll send you where I end up
      [pickup]
   > Come over here then
      yeah ok, just call me
   > Maybe tomorrow
      yeah no worries, not going anywhere lol
> Living the dream
   haha pretty much
   door's open if you wanna come by

=== cal_strip_club
from: cal
hangout: yes

if I said strip club what would you say
> I'd say who's paying
   split it?
   > Deal
      let's gooo
      > I'll pick you up
         hell yeah, check your map
         [pickup]
      > Meet me there
         call me when you're outside
   > You still owe me from last time
      ok forget I said anything
> I'd say Lucia would kill me
   haha yeah she would
   beers at the Rusty then

# Cal, more ------------------------------------------------------------------------

=== cal_lucia_plans
from: cal
hangout: yes

you and lucia doing anything later?
> Nah why
   wanna hang?
   > We'll come get you
      sick. sending you my spot
      [pickup]
   > Just me today
      that works too. call me when you're out
   > Maybe later
      cool cool
> Yeah we got plans
   ok have fun
   tell her I said hey

=== cal_scanner
from: cal

think I just heard you on the scanner
> What'd they say?
   guy driving like an idiot
   > Could be anyone
      they said it twice though
   > Yeah that's me
      haha knew it
      they lost you by the way
> Wasn't me
   that's what I told the scanner

=== cal_lucia_like
from: cal

does lucia like me?
> Yeah man
   for real?
   > She thinks you're funny
      haha nice
      wait funny how
   > For real
      [bond +3]
      ok cool. cool cool cool
> Kinda
   good kinda or bad kinda
   > Good kinda
      ok I'll take it
   > Ask her
      no way
> Why?
   she looked at me weird last time
   > That's just her face
      I'm not telling her you said that
   > Were you talking about aliens again?
      ...
      maybe

=== cal_bottles
from: cal
hangout: yes

found a whole bunch of empty bottles. you know what that means
> Target practice
   hell yeah
   > Coming to get you
      got the bottles. this is me
      [pickup]
   > Meet me somewhere quiet
      call me when you find a spot
> You're finally cleaning up?
   lol no. we're gonna shoot em
   > Ok I'm in, where you at
      right here, hurry up
      [pickup]
   > Later man
      they'll still be here

=== cal_fishing
from: cal
hangout: yes

fish are biting today. I can feel it
> You say that every time
   and one day I'll be right
   > Fine, I'll pick you up
      yesss. sending it
      [pickup]
   > Fine, meet me by the water
      k call me when you're there
> Let's go
   > Want me to come get you?
      please. I'm over here
      [pickup]
   > I'll call you from the boat
      don't start without me
> Too hot
   bro we live in leonida

=== cal_webcam
from: cal

you put tape over your webcam right?
> No?
   dude
   > Who wants to look at me
      wow you really don't get it
   > Ok I'll do it
      thank you
> I don't have a webcam
   that's what they want you to think
   > Go outside Cal
      I was outside yesterday
   > ...
      check your phone too

=== cal_brian_mad
from: cal

is brian mad at me?
> Why would he be?
   I was supposed to fix his radio
   > Did you?
      I looked at it
   > He's fine
      ok good
> Brian's always mad
   ok but more than usual?
   > No
      k thanks
   > Maybe a little
      damn. laying low today then
lori said he's fine but she was laughing when she said it

=== cal_anywhere
from: cal
hangout: yes

take me somewhere
> Where?
   dunno. anywhere but here
   > On my way
      legend. I'm here
      [pickup]
   > Come to me
      ok, you gotta call me though or I'll fall asleep
> Get a car
   why, I got you
   > lol ok where are you
      sending it now
      [pickup]
   > Get a cab
      with what money

=== cal_lucia_going
from: cal
after: cal_lucia_like

so how's it going with you and lucia
> Good man
   good. you guys are like the only normal couple I know
   > We rob people Cal
      yeah but you do it together
   > Thanks man
      [bond +2]
      anytime
> It's complicated
   you wanna talk about it?
   > Not really
      oh thank god. I'm bad at this
   > Over a beer maybe
      now that I can do. call me whenever

=== cal_vice_night
from: cal
hangout: yes
hours: 21-3

can't sit here anymore. vice?
> Let's go
   > I'll come grab you
      wearing my good shirt. here
      [pickup]
   > I'm already here
      dude. call me over
> It's late
   it's vice. nothing's late
   > Ok fine, where you at
      already outside lol
      [pickup]
   > You paying?
      no but call me anyway
   > Go to bed
      ok dad

=== cal_beach
from: cal
hangout: yes
hours: 10-18

beach?
> You hate the beach
   I hate the sand. beach is fine
   > Put your shorts on
      they're on. come find me
      [pickup]
   > Meet me there
      ok. find some shade then call me
> Lucia's coming too
   nice
   > We'll pick you up
      ok I'm not moving from here
      [pickup]
   > We'll call you
      k I'll look for my sunscreen
> Nah
   yeah me neither actually

=== cal_jetski
from: cal
hangout: yes
hours: 9-19

you ever think about just stealing a jet ski
> All the time
   today?
   > Hell yeah, where are you
      here. I'm bringing a towel
      [pickup]
   > I'll get one, wait for my call
      ok waiting
> Cal
   I'm just asking
   > Fine, let's go
      knew it. location's coming
      [pickup]
   > No
      boo

=== cal_out_of_beer
from: cal
hangout: yes

we're out of beer
> We?
   ok me. I'm out of beer
   > Let's go get some
      you're the best. I'm here
      [pickup]
   > Come out for one
      twist my arm. call me when you're there
> That's an emergency
   thank you for taking this seriously
   > I'm coming
      I'll be standing here looking sad
      [pickup]
   > Drink some water
      it's got stuff in it

=== cal_sangria
from: cal

lori gave me some of her sangria. can't feel my face
> How much did you have?
   I don't know, she keeps filling it up
   > Drink some water
      there's fruit in it though
   > Need a ride?
      yes please. think I'm here
      [pickup]
> Rookie
   I looked away for one second and it was full again
   brian's just sitting there laughing

=== cal_road_trip
from: cal
hangout: yes

wanna do a road trip? like way up north
> How far?
   till the radio gets weird
   > Ok I'll come get you
      packing snacks. here's where I am
      [pickup]
   > I'm already up here
      without me?? call me over
> Just us?
   bring lucia if she wants
   > She's in
      nice. call me when you're leaving
   > Just us
      ok good, she'd hate my music. sending it
      [pickup]
> Can't today
   it's ok, north isn't going anywhere

=== cal_hurt
from: cal
when: hurt

hospital food is terrible btw
> You good?
   yeah just bruises
   > That one's on me
      [bond +3]
      little bit yeah. we're cool though
   > You did good out there
      really?
      tell lucia I was brave
> You ate it?
   twice

=== cal_heist
from: cal
when: heist

holy shit we actually did that
> Delete this
   right
   holy shit we went to the store
   > Better
      hands are still shaking lol
   > Cal
      ok ok I'm deleting it
> You did great
   [bond +3]
   dude I was so scared
   > Couldn't tell
      good. don't tell lucia
   > Me too
      no way

=== cal_dance
from: cal
when: dance

please tell me nobody filmed that
> Filmed what?
   me dancing
   > You killed it
      [bond +2]
      I kinda did right
   > What dancing?
      ok rude
> Lucia's seen it
   what did she say
   > Nothing, she just laughed
      yeah that's fair
   > She wants you to teach her
      now I know you're lying

# Cal to Lucia

=== cal_to_lucia
from: cal
for: lucia

hey it's cal. jason's friend
> I know who you are Cal
   oh cool
   > What's up?
      nothing, just making sure I had the right number
   > How'd you get this number?
      jason. I asked him. normal way
> Which Cal?
   there's another one?
   > Relax, I'm kidding
      haha ok. you're scary sometimes
   > Yeah, he's cooler
      figures
[bond +2]

=== cal_lucia_beer
from: cal
for: lucia
hangout: yes

jason's not answering. you wanna get a beer?
> Sure why not
   oh. didn't think you'd say yes
   > I'll come get you
      ok I'll be here. standing normal
      [pickup]
   > Come meet me
      k call me when you're there
> So I'm second choice?
   no! I mean
   ok yeah
   > lol where are you
      right here. first one's on me
      [pickup]
   > Goodnight Cal
      yeah I walked into that
> He's sleeping
   it's always something with that guy

# Brian ---------------------------------------------------------------------------

=== brian_drive
from: brian
hangout: yes

You around? Feel like going for a drive
> Sure, where to?
   Nowhere. That's the point
   > I'll come get you
      Good. I'll send you the location
      [pickup]
   > Come to me
      Ok, call me when you're ready
> Not today Brian
   Alright. Road's not going anywhere

=== brian_fishing
from: brian
hangout: yes

Hey Jason, been a while since we went fishing
> Yeah it has
   Well let's go then
   > I'll come get you
      Sending you where I am
      [pickup]
   > Just meet me here
      Ok, give me a call when you're set
> You never catch anything
   Neither do you
   > Fine, I'll pick you up
      Loser buys the beer. Here's where I'm at
      [pickup]
   > Fine, meet me at the water
      Call me when you find a good spot
   > Maybe next week
      That's what you said last week

=== brian_shooting
from: brian
hangout: yes

I need to get out of here. Wanna go shoot some guns?
> Always
   Good man
   > I'll swing by and get you
      Already out the door. I'll send you the location
      [pickup]
   > Meet me out there
      Call me when you find somewhere quiet
> Lori mad at you?
   No comment
   > Ok I'm coming
      Thank you. This is where I'm hiding
      [pickup]
   > Come over then
      Call me and I'm there
   > You're on your own
      Yeah I figured

=== brian_sunset
from: brian
hangout: yes
hours: 16-19

Gonna be a good sunset tonight. Wanna take a boat out?
> I'm in
   Good
   > I'll pick you up
      Ok, check your map
      [pickup]
   > I'll grab a boat first
      Smart. Call me when you're at the water
> Who's driving?
   You are. I'm drinking
   > Haha ok, where are you?
      Right here
      [pickup]
   > Meet me at the water
      I can do that. Just call me
   > Pass
      Your loss kid

=== brian_beers
from: brian
hangout: yes

Beer at the Rusty?
> You buying?
   I give you a place to live and you want a beer too
   > Yes
      Fine
      > Where are you?
         Not far. Sending it now
         [pickup]
      > Meet me there
         Call me when you're at the bar
   > Ok I'll buy
      Then I'm definitely coming
      > I'll come get you
         Even better. I'll send you the location
         [pickup]
      > See you there
         Give me a ring when you get there
> Can't right now
   Ok. Next time

=== brian_sangria
from: brian
hangout: yes

Lori made sangria again
> How much?
   Too much
   > I'll come by
      Please do
   > Get out of there, I'll pick you up
      Say no more. I'll walk out and send you where I am
      [pickup]
   > Come over here instead
      Gladly. Just call me
> Good luck
   Thanks a lot

=== brian_airboat
from: brian
hangout: yes

You ever take an airboat out in Grassrivers?
> Couple times
   I used to know every inch of that place
   > Wanna go out there?
      Yeah why not
      > I'll come get you
         Alright, this is where you'll find me
         [pickup]
      > Meet me there
         Call me when you've got a boat
   > I bet you did
      Long story. Better if I don't text it
> Too many gators
   They're not the ones you gotta worry about out there

=== brian_early
from: brian
hangout: yes
hours: 5-8

You awake?
> Barely
   Best time of day. Nobody on the water
   > Let's take a boat out
      Now you're talking
      > Where do I get you?
         I'll send it to you
         [pickup]
      > Meet me at the dock
         Call me when you're there
   > I'm going back to bed
      Suit yourself
> No
   Funny

=== brian_cal
from: brian
hangout: yes

Cal's been talking to me about helicopters for an hour
> Sorry man
   Get me out of here
   > I'll come get you
      Drive fast. I'll send you the location
      [pickup]
   > Come over
      Call me so I can leave
> He might be right
   Not you too

=== brian_city
from: brian
hangout: yes
hours: 19-2

Haven't been up to Vice in a while. You wanna go?
> Yeah let's do it
   Alright
   > I'll drive
      Good, I hate the traffic. Here's where I'm at
      [pickup]
   > I'm up here already
      Well then call me over
> You hate it up there
   I hate the traffic
   > So you wanna go or not
      Yeah I do
      > Then I'll come get you
         I'll put it on your map
         [pickup]
      > Meet me up there
         Ok. Call me when you're there
   > Let's stay down here then
      Even better. Call me if you want a beer

# Brian, with Lori and Lucia ------------------------------------------------------

=== brian_lori_invite
from: brian
hangout: yes
hours: 13-20

Lori's asking if you and Lucia are coming by
> We'll come by later
   I'll tell her. She'll act like she's not excited
> Just me today
   Everything ok with you two?
   > Yeah she's just busy
      Good. Door's open. Or call me and I'll come to you
   > We had a fight
      Buy her something. Don't ask me what
> Rather get you out of there
   Don't let Lori hear that
   > I'll pick you up
      I'll be down the road. Check your map
      [pickup]
   > Come over here
      Give me a call and I'm out the door

=== brian_lucia_how
from: brian

How's Lucia doing?
> She's good
   Good. That girl's been through enough
   [bond +2]
   > She likes you too you know
      She's got good taste
      Except for you
   > Yeah she has
      Well she's got you now. Don't screw it up
> Better than me
   That's not hard
> Why?
   Can't a man ask
   Ok, Lori wanted to know

=== brian_lucia_boat
from: brian
hangout: yes

Taking a boat out later. Is Lucia gonna join or is it just us?
> Just us
   Fine by me. More beer
   > I'll come get you
      Sending you where I am now
      [pickup]
   > Meet me at the water
      Call me when you've got the boat
> She's coming too
   Then I'll behave
   > We'll come get you
      Alright. I'll be waiting right here
      [pickup]
   > We'll call you from the water
      Ok. Don't leave without me
> Not today
   Ok. Tell her I said hi

=== brian_lori_mad
from: brian

I forgot our anniversary
> Oh man
   Yeah
   > Flowers?
      It was yesterday. Flowers won't fix it
   > You're dead
      I know. I slept on the boat
> Which wife?
   Funny. The one I live with
Don't bring it up if you see her

=== brian_advice
from: brian
after: brian_lucia_how

I've been married three times. You want some advice?
> Sure
   Say sorry first. Figure out why later
   > That work for you?
      I said three times, didn't I
   > I'll remember that
      [bond +2]
      Good. Lucia will thank me
> From you? No
   Fair

=== brian_boatyard
from: brian
hangout: yes
hours: 8-14

Been looking at the same busted engine all morning. I need a break
> Want a beer?
   Need one
   > I'll come get you
      Thank god. This is where I'll be
      [pickup]
   > Come find me
      Just call. I'll leave the tools here
> Want a hand?
   From you? No. I want a beer
   > Ok I'm coming
      I'll start walking. Here
      [pickup]
   > Come over then
      Call me. I'm done with this thing
> You'll figure it out
   That's what I told the customer

=== brian_keys_drive
from: brian
hangout: yes

When's the last time you just drove around the Keys with the windows down
> Too long
   Let's fix that
   > I'm coming to get you
      I'll be by the road. Look for the old guy
      [pickup]
   > Come to me, I'll drive
      Ok. Call me and I'm on my way
> Yesterday
   And you didn't call me
   > Get ready then
      Been ready. I'll send you the location
      [pickup]
   > My bad
      Call me next time you go

=== brian_lori_shot
from: brian
hangout: yes

Lori says she's a better shot than me
> She probably is
   You're supposed to be on my side
   > Let's go practice then
      Good. Pick me up here, away from the house
      [pickup]
   > Bring her along
      No way. Call me and I'll come alone
   > I'm staying out of this
      Smart
> Let's find out
   Not with her watching
   > I'll pick you up
      Ok. Don't honk. Meet me at this spot
      [pickup]
   > Meet me out there
      Call me when you've got a place picked

=== brian_old_days
from: brian

Found one of my old logbooks today. Boats, dates, all of it
> Bet you miss it
   The money, yeah. Not the looking over my shoulder
   > You still do that
      Yeah. Old habits
   > What changed?
      I got old. And they got better radar
> You should burn that
   Lori said the same thing
   > Listen to her
      I always do. Eventually
   > Can I read it first?
      Ha. No
[bond +2]

=== brian_news
from: brian

Saw the news. That you and Lucia?
> Wasn't us
   Sure it wasn't
   > Did we look good?
      Lucia did
   > What are they saying?
      Not much. They don't have your names. Keep it that way
> Is it bad?
   Nobody down here is gonna say a word
   Just lay low a while
Lori turned it off. She worries about you two

=== brian_hiding
from: brian
hangout: yes
hours: 12-22

Lori's got friends over. I've been hiding in the garage for an hour
> How many friends?
   Four. All of them loud
   > I'll get you out
      I'll go out the back. Meet me here
      [pickup]
   > Come hang with me
      Yes. Call me, I'll say it's work
   > Stay strong
      I'll remember this
> Go say hi
   I did. That's why I'm in the garage
   > Want a ride?
      Please. I'm at this spot
      [pickup]
   > Want a beer?
      Call me from the bar and I'll be there

=== brian_lucia_shoot
from: brian
hangout: yes

Does Lucia wanna come shooting with us sometime? I hear she's good
> Better than me
   That I wanna see
   > We'll come get you
      Ok. I'll wait for you two right here
      [pickup]
   > We'll call you
      Do that. I'm free all day
> It's just me today
   You'll do
   > I'll pick you up
      Fine. Look at your map
      [pickup]
   > Come out here
      Call me when you're set up
> She's busy
   Another time then. Tell her I asked

=== brian_rent
from: brian

You know what today is
> What?
   Rent day
> Not my birthday
   No. Rent day
> I don't pay rent
   I know. I just like to remind you
   > What do you want Brian
      Nothing yet
   > And I appreciate it
      [bond +2]
      I know you do
Does Lucia like it there?
> She does
   Good. Then clean it up a little
> She wants a pool
   It's the Keys. There's water everywhere

=== brian_cant_sleep
from: brian
hangout: yes
hours: 21-2

Lori went to bed at nine. I'm wide awake
> Come out then
   At my age?
   Alright
   > I'll come get you
      Quiet when you pull up. I'm over here
      [pickup]
   > Meet me in Vice
      Call me when you know where
> Watch some tv
   I am. It's garbage
   > Ok get your shoes
      Already on. Sending it
      [pickup]
   > Night Brian
      Yeah, night

=== brian_beach
from: brian
hangout: yes
hours: 9-16

Too nice out to work. Beach?
> Let's go
   > I'll come get you
      I told Lori I'm working. Here's where I am
      [pickup]
   > I'm already here
      Of course you are. Call me over
> Lori letting you out?
   She'll come too if you want her there
   > Sure, why not
      Then call her too. She won't wait for me
   > Just us
      Ok. Call me when you're at the beach
> I'm working
   Since when

=== brian_hurt
from: brian
when: hurt

Doctor says I'm too old for this
> You ok?
   I'm fine. Sore
   > Sorry about that
      [bond +3]
      Don't be. I knew what I was doing
   > Take it easy
      Lori's making sure of that
> Doctor's right
   I know he is. Don't tell Lori I said that
She's not talking to you this week by the way

=== brian_heist
from: brian
when: heist

Haven't done that in a long time
> How'd it feel?
   Too good. That's the problem
> You did great
   [bond +3]
   I was slow. But thanks
If Lori asks, we were fishing
> Catch anything?
   Yeah. A good one
> Fishing. Got it
   Good man

=== brian_drink
from: brian
when: drink

My head hurts
> You said one beer
   I said one more. That's different
> Worth it
   [bond +2]
   Yeah it was
Lori thinks this is hilarious

# Brian to Lucia

=== brian_lucia_call
from: brian
for: lucia

Hey Lucia, it's Brian. You know where Jason is?
> He's around
   Good. Tell him to pick up his phone
> No idea
   Yeah that sounds like him
You doing ok down here?
> Getting used to it
   [bond +2]
   It grows on you. Lori says come by any time
> It's hot
   This is nothing. Wait till August

=== brian_lucia_out
from: brian
for: lucia
hangout: yes

Lori says I should ask you along more. You wanna get a drink?
> Is Jason coming?
   Up to you. He never pays anyway
   > I'll come get you
      Ok. I'll send you where I am
      [pickup]
   > Meet me there
      Give me a call when you're there
> Sure
   Good. She'll be happy I asked
   > Where are you?
      Right here, take your time
      [pickup]
   > Come to me
      Ok. Just call
> Not today
   Alright. I'll tell her I tried

]==]
