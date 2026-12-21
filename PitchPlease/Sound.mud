// Scale-aware pitch correction for one voice, 65–900 Hz.
plugin PitchPlease "Crp7" {
    view "View.mudx";
    param snap: Float = 100 in 0..100 smooth 12ms;
    param glide: ms = 32ms in 0ms..180ms smooth 20ms;
    param root: Choice = C { C=0, Db=1, D=2, Eb=3, E=4, F=5, Gb=6, G=7, Ab=8, A=9, Bb=10, B=11 };
    param scale: Choice = Chromatic { Chromatic=0, Major=1, Minor=2, Pentatonic=3 };
    param range: Choice = Auto { Auto=0, Low=1, Mid=2, High=3 };
    param tracking: Float = 50 in 0..100 smooth 15ms;
    param humanize: Float = 0 in 0..100 smooth 15ms;
    param reference: Hz = 440Hz in 415Hz..466Hz smooth 20ms;
    // One 12-bit mask per octave. The edit belongs to its key and scale.
    param link "Link octaves": Choice = Off { Off=0, On=1 };
    param edited "Edited scale": Float = 0 in 0..48;
    param keys1 "C1 to B1": Float = 4095 in 0..4095;
    param keys2 "C2 to B2": Float = 4095 in 0..4095;
    param keys3 "C3 to B3": Float = 4095 in 0..4095;
    param keys4 "C4 to B4": Float = 4095 in 0..4095;
    param keys5 "C5 to B5": Float = 4095 in 0..4095;
    param keys6 "C6 to B6": Float = 4095 in 0..4095;
    param freedom "Capture": Float = 0 in 0..100 smooth 12ms;
    param vibrato "Vibrato": Float = 0 in 0..150 smooth 20ms;
    param transpose "Transpose": Float = 0 in -12..12 smooth 18ms;
    param formant "Formant": Float = 0 in -4..4 smooth 23ms;
    param perform "MIDI target": Choice = Off { Off=0, On=1 };
    param power "Correction": Choice = On { Off=0, On=1 };
    param tolerance "Note tolerance (cents)": Float = 0 in 0..40 smooth 10ms;
    param transition "Note transition": ms = 0ms in 0ms..160ms smooth 10ms;
    buffer source = 64ms;
    buffer curvature = 64ms;
    buffer contour = 18ms;
    state lp1 = 0;
    state lp2 = 0;
    state lp3 = 0;
    state corr = 0;
    state strength = 0;
    state detectorBass = 0;
    state previous = 0;
    state previous2 = 0;
    state slopePower = 0;
    state noisePower = 0;
    state hiss = 0;
    state air = 0;
    state breath = 0;
    state priorPeriod = 0;
    state centerPower = 0;
    state balance = 0;
    state residual = 0;
    state refractory = 0;
    state quiet = 0;
    tail 64ms;
    state sustainAge = 0;
    state anchor = 0;
    state smoothed = 0;
    state slope = 0;
    state lastCross = 0;
    state sinceTurn = 0;
    state extreme = 0;
    state halfCycle = 0;
    state width = 0;
    state midpoint = 0;
    state drifting = 0;
    state fastest = 0;
    state stillPitch = 0;
    state slideLeft = 0;
    state steadyAge = 0;
    state inactiveAge = 0;
    state biasAge = 0;
    state pitchBias = 0;
    state previousScale = 0;
    state stillTime = 0;
    state lastPitch = 0;
    state running = 0;
    state lastAverage = 0;
    state movement = 0;
    state intent = 0;
    state cycles = 0;
    state travel = 0;
    state toneSlip = 0;
    state key = 0;
    state shift = 0;
    state center = 0;
    state frequency = 0;
    state turns = 0;
    state real = 0;
    state quad = 0;
    state phase = 0;
    state voice = 0;
    state leftAge = 0;
    state rightAge = 0;
    state slip = 0;
    state lock = 0;
    state wet = 0;
    state candidate = 0;
    state dwell = 0;
    state boundaryHold = 0;
    state transitionStart = 0;
    state transitionPhase = 1;
    state wasActive = 0;

    process {
        // Both channels follow one pitch contour. Unvoiced material stays dry.
        let mono = (input + other) * 0.5;
        let floorHz = select(range == 3, 196Hz, select(range == 2, 110Hz, 65Hz));
        let ceilHz = select(range == 1, 330Hz, select(range == 2, 550Hz, 900Hz));
        // Do not let isolated broadband attacks enter either the detector
        // or the repeating buffers. Predict them from the previous cycle
        // and leave the difference on the direct path.
        let expected = read(source, max(1,priorPeriod)/samplerate);
        // A sharp change in curvature can also be a vowel or a bend.
        // Only replace a sample when the local slope and the previous
        // cycle agree on the excursion. Otherwise the predicted sample
        // itself can cause a click when the pitch is moving.
        let local = 2*previous-previous2;
        let innovation = abs(mono-local);
        let disagreement = abs(expected-local);
        let edge = sqrt(slopePower);
        let isolated = clamp((innovation-7*edge-.0001)/(4*edge+.0001),0,1);
        let agreement = clamp(2-4*disagreement/max(innovation,.0001),0,1);
        // A consonant can cut through the peak of a periodic waveform.
        // Reserve single-sample substitution for outliers that dominate
        // both the vowel level and the predicted sample itself.
        let level = sqrt(max(1e-10,centerPower));
        let prominent = clamp(innovation/max(level,abs(local))-1,0,1);
        let reject = isolated*agreement*prominent;
        let impulse = select(voice>.8 && refractory<=0,reject,0);
        refractory = select(impulse>.2,samplerate*1ms,max(0,refractory-1));
        let clean = lerp(mono,expected,impulse);
        let slopeError = clean-2*previous+previous2;
        slopePower = lerp(slopePower,slopeError*slopeError,1-exp(-1/(samplerate*6ms)));
        // Fast, scale-independent consonant detector. A bright *periodic*
        // component cancels against the previous cycle; hiss does not.
        // Store each second difference once. Reading that history at one
        // lag avoids differencing across a pitch update and also supplies
        // both interpolators below.
        let priorSlope = read(curvature,max(1,priorPeriod)/samplerate);
        let rough = abs(slopeError-priorSlope);
        let scaled = rough*clamp(samplerate/48000Hz,.45,2);
        // Measure sustained aperiodic energy. One steep glottal pulse
        // must not splice unshifted harmonics into a shifted vowel.
        let errorRatio = min(1,scaled/level);
        noisePower = lerp(noisePower,errorRatio*errorRatio,1-exp(-1/(samplerate*.75ms)));
        let noise = clamp((sqrt(max(0,noisePower))-.16)*6,0,1);
        hiss = max(noise,hiss*exp(-1/(samplerate*5ms)));
        // Smooth both the amount of dry air and its rate of change.
        // An instantaneous slope change in this crossfade can tick.
        let airflow = 1-exp(-1/(samplerate*.55ms));
        air = lerp(air,hiss,airflow);
        breath = lerp(breath,air,airflow);
        let recentSlope = previous2-previous;
        previous2 = previous;
        previous = clean;
        write(source,clean);
        write(curvature,slopeError);
        // Reduce the influence of low rumble on the correlation search.
        // A gentle slope still admits bass fundamentals. The audio and
        // fractional period fit both retain the original low frequencies.
        detectorBass = lerp(detectorBass,clean,1-exp(-tau*300Hz/samplerate));
        let estimate = pitchHz(clean-detectorBass,floorHz,ceilHz);
        observe certainty = pitchConfidence();
        // Refine the tracker's period on the latest few milliseconds. Fit
        // the error against the derivative of the preceding low-passed
        // cycle. This estimates a fractional delay without a new lag search.
        let coarse = max(estimate,65Hz);
        let period = samplerate/coarse;
        let pole = 1-exp(-tau*1700Hz/samplerate);
        lp1 = lerp(lp1,clean,pole);
        lp2 = lerp(lp2,lp1,pole);
        lp3 = lerp(lp3,lp2,pole);
        let delayed = read(contour,period/samplerate);
        let ahead = read(contour,(period-1)/samplerate);
        let behind = read(contour,(period+1)/samplerate);
        let gradientLag = (ahead-behind)*.5;
        let deltaLag = (delayed-lp3)*gradientLag;
        let bandwidth = 1-exp(-1/(samplerate*1.5ms));
        let energy = gradientLag*gradientLag;
        corr = lerp(corr,deltaLag,bandwidth);
        strength = lerp(strength,energy,bandwidth);
        // d(semitones)/d(period) = -12 / (period * ln 2). Keep
        // consonants and octave reclassifications out of this local fit.
        let refine = clamp((35ms-glide)/25ms,0,1)*clamp((certainty-.78)*7,0,1);
        let fine = clamp(-corr/(strength+1e-10)/period*17.312,-.35,.35)*refine;
        let hz = coarse*exp2(fine/12);
        write(contour,lp3);
        let cycle = samplerate / hz;
        priorPeriod = cycle;
        let speed = 1 - exp(-1 / (samplerate * 4ms));
        // A brief fall in confidence during a voiced syllable should not
        // switch to dry audio and immediately reacquire the same pitch.
        let voiced = certainty > 0.96 - 0.0032 * tracking - .06 * voice;
        voice = lerp(voice, select(voiced, 1, 0), speed);

        // Segment note attacks before smoothing. Only slow the sustained part.
        let offset = 12 * log2(coarse / reference);
        let note = 69 + offset;
        // Follow the shape of complete half-cycles. Continuous vibrato can
        // cross several piano keys. A step or plateau is a new note instead.
        let moving = abs(note-stillPitch)>.004;
        stillPitch = select(moving,note,stillPitch);
        stillTime = select(moving,0,min(stillTime+1,samplerate*1s));
        let plateau = stillTime>samplerate*27ms;
        // During the first few milliseconds the tracker may revise its
        // initial period. Don't let that stale estimate simulate a slide.
        // Once locked, keep the contour through ordinary pitch movement.
        let reset = voice<.1 || abs(note-lastPitch)>select(voice<.8,.09,.65);
        lastPitch = note;
        smoothed = select(reset,note,lerp(smoothed,note,1-exp(-1/(samplerate*10ms))));
        let up = smoothed > lastCross+.125;
        let down = smoothed < lastCross-.125;
        let turn = (up && slope<0) || (down && slope>0);
        let span = abs(lastCross-extreme);
        // The peak velocity of a sinusoid is pi/2 times its mean
        // absolute velocity. A trill spends much more time at each end.
        let smoothArc = fastest*sinceTurn < span*samplerate*10ms*2.47;
        fastest = select(turn || reset,0,max(fastest,abs(note-smoothed)));
        let validArc = smoothArc && sinceTurn>samplerate*41ms && sinceTurn<samplerate*161ms && span>.13 && span<3.7;
        let consistent = abs(sinceTurn-halfCycle)<halfCycle*.65 && span<width*2.4 && width<span*2.4;
        let expired = sinceTurn>samplerate*165ms || (cycles>=2 && sinceTurn>halfCycle*1.55);
        let escaped = cycles>=2 && abs(smoothed-midpoint)>width*.72+.105;
        let resetArc = reset || expired || escaped || voice<.5 || plateau;
        let continuing = cycles>=2;
        cycles = select(resetArc,0,select(turn,select(validArc,select(consistent,min(4,cycles+1),1),0),cycles));
        // Integrate in pitch space so narrow and asymmetric swings can
        // still have the same centre. Stop accumulating on a long hold.
        let average = running / max(1,sinceTurn);
        running = select(reset || turn,smoothed,select(sinceTurn<samplerate*1s,running+smoothed,running));
        let pair = (average+lastAverage)*.5;
        // Compare successive full cycles before updating the centre.
        // A moving centre is weak evidence for either neighbouring key.
        drifting = select(cycles<3,0,select(turn,clamp((abs(pair-midpoint)-.1)*10,0,1),drifting));
        midpoint = select(turn && cycles>=2,select(continuing,lerp(midpoint,pair,.7),pair),midpoint);
        lastAverage = select(turn,average,lastAverage);
        extreme = select(resetArc,0,select(turn,lastCross,extreme));
        halfCycle = select(turn,select(cycles>=2,lerp(halfCycle,sinceTurn,.4),sinceTurn),halfCycle);
        width = select(turn,select(cycles>=2,lerp(width,span,.4),span),width);
        sinceTurn = select(reset || turn,1,min(sinceTurn+1,samplerate*1s));
        slope = select(reset,0,select(up,1,select(down,-1,slope)));
        lastCross = select(reset || turn,smoothed,select(slope>0,max(smoothed,lastCross),min(smoothed,lastCross)));
        let stable = cycles>=2;
        travel = select(resetArc,0,lerp(travel,select(stable,1,0),1-exp(-1/(samplerate*16ms))));
        let nearArc = cycles==1 && abs(smoothed-lastAverage)<width*.93+.24;
        let editedHere = round(edited) == 1 + root + scale*12;
        let hard = glide<5ms;
        // A repeated vibrato can cross the chromatic boundary on every
        // swing. Follow its centre until the arc expires or the pitch
        // escapes. Keep the instantaneous pitch for the actual bend.
        let direct = hard && !editedHere && perform==0 && tolerance<1 && vibrato<1 && scale<=2;
        let inSwing = direct && abs(note+fine-midpoint)<width*.72+.105;
        let useCentre = stable && (!hard ||
            abs(midpoint-note)*max(0,1-vibrato/100)<select(inSwing,1.2,.29));
        // Preserve the instantaneous attack. A steady vowel gives us
        // stronger evidence for the last key than a moving pitch does.
        // Accumulate that evidence over time and spend it during a
        // brief excursion. Lose it immediately on a jump or release.
        let hardLock = direct && scale==0
            && voice>.995 && !stable && abs(note-smoothed)<.25;
        let alignedPitch = abs(smoothed-note)<.025 && abs(key-note)<.47;
        steadyAge = select(reset || voice<.95 || abs(key-note)>.72,0,
            clamp(steadyAge+select(alignedPitch,1,-1),0,samplerate*130ms));
        let sustained = hardLock && steadyAge>samplerate*85ms;
        // Let the instantaneous estimate contribute while arriving
        // at a note. Only bypass confirmation when the average has
        // also approached the boundary. Hold the averaged key until
        // there is evidence of a new step.
        let arriving = hardLock && !sustained && (sustainAge<samplerate*85ms || abs(note-center)>1);
        let passing = arriving && abs(note-key)>.59 && abs(smoothed-key)>.46;
        let recent = lerp(smoothed,note+fine,select(arriving,.4,0));
        // On a small legato step the coarse and fractional estimates
        // settle before the slow average reaches the new key. Count this
        // agreement as confirmation once both have crossed the midpoint.
        let landedStep = sustained && abs(note-smoothed)<.07 && abs(fine)<.02
            && abs(smoothed-key)>.52 && abs(note+fine-key)>.54;
        // A departure from an established note is stronger evidence
        // than a pitch fluctuation on a new attack. A fast slide can
        // also run out of correction range before the average catches up.
        let instantaneous = note+fine;
        let trend = instantaneous-smoothed;
        let leaving = abs(instantaneous-center)+.35*abs(fine)>.44 || abs(instantaneous-key)>.68;
        let launch = steadyAge>samplerate*40ms && voice>.91 && abs(trend)>.09 && leaving;
        slideLeft = select(!direct || reset || stable,0,
            select(launch,samplerate*40ms,max(0,slideLeft-1)));
        let sliding = slideLeft>0;
        // Predict only the destination. Limit the extrapolation during
        // fast motion and stop leading when the two estimates disagree.
        let lead = clamp(1*fine+.15*trend,-.3,.3);
        let confidence = select(fine*trend>0,clamp(1.5-3*abs(trend),.4,1),0);
        let predicted = instantaneous+lead*confidence;
        let liveNote = select(sliding,predicted,
            select(hardLock && !passing && !landedStep,recent,select(hard,instantaneous,note)));
        // One bend may just be the approach to a new note. At fast
        // settings wait for a second swing before tuning its centre.
        let gentle = clamp((glide-20ms)/12ms,0,1);
        let tentative = lerp(note,lastAverage,gentle);
        let decision = select(useCentre,midpoint,select(nearArc && !hard,tentative,liveNote));
        let newNote = reset || abs(decision-anchor)>.82;
        anchor = select(newNote,decision,anchor);
        sustainAge = select(newNote,0,min(sustainAge+1,samplerate*1s));
        let held = clamp((sustainAge-samplerate*75ms)/(samplerate*130ms),0,1);
        center = select(newNote,note,lerp(center,note,1-exp(-1/(samplerate*68ms))));
        observe vibratoDepth = (note-midpoint)*travel*100;
        // In natural mode correct the mean of a wide vibrato. A zero
        // retune time still permits a deliberately flat, hard-tuned sound.
        let natural = select(perform==1,0,clamp((glide-5ms)/15ms,0,1));
        let preserve = natural*clamp(width,.7,1);
        let expression = vibrato/100 + preserve*max(0,1-vibrato/100);
        let tune = lerp(note,midpoint,expression*travel);
        let follow = select(nearArc,lerp(note,tentative,natural),tune);
        let anchored = voice > .92 && abs(note-center) > .025 && !stable;
        let steer = select(anchored,clamp((key-note)*.3,-.04,.04),select(stable,clamp((key-midpoint)*.3,-.045,.045),0));
        // Rotate the interval pattern at block rate. One key is one bit.
        let pattern = select(scale==1,2741,select(scale==2,1453,select(scale==3,661,4095)));
        let rotated = pattern * exp2(root);
        let allowed = rotated % 4096 + floor(rotated/4096);
        // Apply the user's note tolerance only to an existing lock.
        let radius = select(voice>.1 && key>0,tolerance/100,0);
        let bias = clamp(key-decision,-radius,radius);
        // Learn a singer's persistent sharp/flat tendency in a diatonic
        // scale. Move only the decision boundaries, never the output
        // tuning. With zero tolerance and maximum steering, at least 15
        // cents around each scale note remain. Reset on a key change.
        let adapt = direct && scale>0 && power==1 && snap>0;
        let scaleId = 1+root+scale*12;
        inactiveAge = select(voice>.1,0,min(inactiveAge+1,samplerate*1s));
        let keepBias = adapt && previousScale==scaleId && inactiveAge<samplerate*200ms;
        previousScale = select(adapt,scaleId,0);
        // A single attack gives little evidence of a persistent offset.
        // Build trust over voiced input before moving the boundary far
        // enough to compete with the next semitone.
        biasAge = select(!keepBias,0,min(biasAge+select(voiced,1,0),samplerate*650ms));
        let evidence = biasAge/(samplerate*650ms);
        let offsetBias = select(keepBias,clamp(pitchBias,-.30,.30)*evidence,0);
        let nearest = nearestNote(decision+select(sliding,0,steer)+bias-offsetBias,24,
            select(editedHere,keys1,allowed), select(editedHere,keys2,allowed),
            select(editedHere,keys3,allowed), select(editedHere,keys4,allowed),
            select(editedHere,keys5,allowed), select(editedHere,keys6,allowed));
        let deviationIn = select(useCentre,midpoint,smoothed)-nearest;
        let reliable = voice>.97 && certainty>.88 && abs(deviationIn-offsetBias)<.85;
        pitchBias = select(!keepBias,0,select(reliable,
            lerp(pitchBias,clamp(deviationIn,-.8,.8),1-exp(-1/(samplerate*650ms))),pitchBias));
        let playing = perform==1 && midiVelocity(0)>0;
        let enabled = (playing || (perform==0 && nearest>=0 && abs(nearest-tune)<=12)) && power==1;
        // Reject momentary key changes during a release or boundary
        // crossing. Initial lock and explicit MIDI targets are immediate.
        dwell = select(candidate==nearest && voiced,min(dwell+1,samplerate*50ms),0);
        candidate = nearest;
        let confirm = clamp(cycle*1.5,samplerate*4ms,samplerate*9ms);
        // A shallow excursion across the midpoint is often vibrato.
        // Release the guard on a settled pitch, or a decisive crossing.
        let shallow = abs(nearest-decision)>.30 && abs(key-decision)<abs(key-nearest);
        let crossing = shallow && !plateau && !stable && abs(key-nearest)<=2;
        // Give a moving voice longer to turn back. Release this extra
        // wait as soon as the pitch steadies on the other side.
        let inMotion = nearArc || abs(note-smoothed)>.06;
        let patience = max(clamp((glide-15ms)/17ms,0,1),select(inMotion,natural,0));
        let guard = select(crossing,lerp(9ms,40ms,patience),confirm/samplerate);
        let landed = abs(note-smoothed)<=.1 && abs(nearest-note)<=.12;
        let swinging = natural>.8 && !plateau && !stable && abs(note-key)<1.85
            && stillTime<samplerate*10ms && fastest<.55 && !landed;
        // A small slide can settle well before reaching the centre of
        // the new key. Shorten confirmation only after continuous voicing
        // and agreement between the tracker and its 10 ms average.
        let automatic = scale==0 && !editedHere && !playing;
        let responsive = natural*(1-gentle);
        let sensitivity = select(automatic,responsive*clamp(1-tolerance,0,1),0);
        let settled = voice>.999 && certainty>.88 && travel<.15 && !stable
            && abs(note-nearest)<.41 && abs(smoothed-nearest)<.42 && abs(note-smoothed)<.11;
        let ordinaryWait = select(swinging,lerp(10ms,48ms,patience),guard);
        // On a held vowel, wait longer if the instantaneous pitch
        // has already started returning from a shallow crossing.
        let returning = abs(note+fine-key)<abs(smoothed-key)-.02;
        let heldWait = select(landedStep,0ms,select(returning,28ms,11ms));
        let hardWait = select(passing,0ms,select(sustained,heldWait,3ms));
        let wait = select(arriving || (sustained && crossing),hardWait,ordinaryWait);
        let confirmation = select(sliding,0ms,lerp(wait,min(wait,13ms),select(settled,sensitivity,0)));
        // Never keep a remote target through a jump in the detector.
        // Otherwise a brief wait can produce an octave of correction.
        let pending = key!=nearest && (abs(key-decision)<.8 || swinging) && voice>.1 && key>0 && nearest>=0 &&
            dwell<confirmation*samplerate;
        let oldKey = key;
        key = select(playing,midiKey(0),select(pending,key,nearest));
        // At zero freedom the entire scale is active. As freedom rises,
        // ease out outside each target rather than jumping between keys.
        let capture = 1-freedom/100;
        let region = clamp((capture-abs(tune-key))/.12,0,1);
        let gate = select(playing,1,lerp(1,region,min(1,freedom/10)));
        // With just one half-cycle the centre is provisional. Avoid a
        // large pull until the next turn confirms it.
        let provisional = !hard && (nearArc || pending) && !playing && scale==0 && !editedHere;
        // The resynthesis heads still contain the recent input. Apply
        // only part of the newest fractional correction during the slide.
        let correctionFine = fine*select(sliding,0.7,1);
        let desired = select(provisional,key-follow,key-tune-correctionFine);
        let hardLimit = select(inSwing && useCentre,1.25,select(sliding,.74,.66));
        let limit = select(!playing && scale==0 && !editedHere,select(hard,hardLimit,.85)+radius,12);
        let bend = clamp(desired,-limit,limit);
        let target = select(voiced && enabled,bend*snap/100*gate,0);
        // Measure movement over time. A momentary change of direction
        // at the top of a scoop should not sound like a settled note.
        // Start a new syllable as moving until there is pitch history.
        let speedError = min(1,abs(note-smoothed));
        // Let a stable attack settle promptly. After lock, slower
        // settings average over a longer window to preserve phrasing.
        let fastMotion = 1-exp(-1/(samplerate*6ms));
        let slowMotion = 1-exp(-1/(samplerate*18ms));
        let motionRate = lerp(fastMotion,slowMotion,select(voice<.97,0,gentle));
        movement = select(voice<.1,.18,lerp(movement,speedError,motionRate));
        // A stopped slide can still have a large movement average. Allow
        // a quicker response once the pitch catches up with its contour.
        // Leave hard tuning, MIDI and the slower lead settings unchanged.
        let settling = clamp((.11-speedError)*22,0,1)*responsive;
        let movingPitch = clamp((max(movement,speedError*.7)-.078-(.05+.03*sensitivity)*settling)*26,0,1);
        let flowing = max(movingPitch,travel);
        // Let a slide finish before pulling towards a tentative scale
        // target. For a confirmed vibrato follow the cycle centre.
        let protection = natural*clamp((120ms-glide)/40ms,0,1)*flowing;
        let unsettled = protection*(1-travel);
        let waiting = pending && !playing && natural>.8 && enabled && voiced;
        // A singer can cross the midpoint twice within a few cycles.
        // Keep the pull weak near that boundary for about 7 ms after
        // the last disagreement, then restore it over a 16 ms decay.
        // Moving towards the note centre restores full strength sooner.
        boundaryHold = select(voice<.1 || !automatic,0,
            select(waiting,1,boundaryHold*exp(-1/(samplerate*16ms))));
        // Keep the wider safety margin through uncertain attacks.
        let confident = clamp((voice-.995)*250,0,1)*clamp((certainty-.82)*10,0,1);
        let nearEdge = clamp((abs(key-note)-lerp(.335,.37,confident))*8,0,1);
        let ease = min(1,boundaryHold*1.55)*sensitivity*nearEdge;
        // After the first full cycle a turn can still be a slide.
        // If the recent pitch clearly favours the other key, ease off
        // until another turn confirms the centre.
        let firstCycleDoubt = select(cycles==2,clamp((abs(smoothed-key)-.54)*12,0,1),0);
        let ambiguous = max(drifting,firstCycleDoubt)*clamp((abs(key-midpoint)-.24)*8,0,1)*sensitivity;
        // When a held key conflicts with the recent average, reduce
        // its pull until the next key has been confirmed.
        let doubt = select(!sliding && hardLock && !plateau && !sustained,
            clamp((abs(smoothed-key)-select(arriving,.48,.47))*16,0,1),0);
        let request = select(waiting,0,target*(1-ease))*(1-unsettled)*(1-ambiguous)*(1-doubt);
        // Blend from the actual bend at a legato key change. A second
        // change can interrupt the ramp. Never glide in from silence.
        let connected = voiced && enabled && snap>0;
        let changed = connected && wasActive>0 && key!=oldKey;
        transitionStart = select(changed,shift,transitionStart);
        let stepSize = 1/max(1,transition*samplerate);
        transitionPhase = select(!connected || transition<=0ms,1,
            select(changed,0,min(1,transitionPhase+stepSize)));
        wasActive = select(connected,1,0);
        let ramp = transitionPhase*transitionPhase*(3-2*transitionPhase);
        let pull = lerp(transitionStart,request,ramp);
        let acquire = 1 - .78*clamp((80ms-glide)/60ms,0,1)*(1-natural)*(1-held);
        // At short settings reach most of the correction within the knob
        // time. Longer settings favour slower settling on a held vowel.
        // A complete vibrato cycle restores the slower response. While
        // sliding, release the previous bend before acquiring the next.
        let quick = responsive*clamp(1-cycles*.5,0,1);
        let response = glide*acquire*lerp(lerp(.35,.13,quick),1,clamp((glide-20ms)/75ms,0,1));
        let release = select(waiting,quick,unsettled*quick);
        let retune = (response + protection*45ms)*(1-.89*release) + held*(humanize/100)*(humanize/100)*70ms;
        let focus = natural*select(plateau,0,1)*2ms*(1-.5*quick);
        intent = lerp(intent,pull,1-exp(-1/max(.001,samplerate*focus)));
        shift = lerp(shift,select(natural>0,intent,pull),1-exp(-1/max(.001,samplerate*retune)));
        // Retain phase on a centred vowel. Hard retune and MIDI still
        // obey fractional offsets all the way down to zero.
        let fade = clamp(abs(shift)*100-1,0,1);
        let correction = shift*lerp(1,fade*fade*(3-2*fade),natural);
        observe current = select(voiced, note, 0);
        observe selected = select(voiced && enabled && snap > 0, key, 0);
        observe cents = correction * 100 * voice;
        observe deviation = select(voiced && enabled,(note-key)*100,0);
        // For small bends let the read heads follow the pitch continuously.
        // This avoids crossfading differently phased upper harmonics. Fade
        // back to unity grain speed on larger shifts for formant retention.
        // Wrap only by whole input periods at output pitch marks.
        let ratio = exp2(clamp(correction+transpose,-12,12)/12);
        let localShift = clamp((1.4-abs(correction+transpose))/.65,0,1);
        let colorRate = exp2(formant/12)+(ratio-1)*localShift;
        let drift = 1-colorRate;
        let next = phase + ratio / cycle;
        let wrap = next >= 1;
        let clear = voice < 0.01;
        // Split a non-integral output period at the exact wrap time.
        let remaining = select(wrap, (next - 1) * cycle / ratio * (1 - ratio), 0);
        let delta = slip + (1 - ratio) - remaining;
        // Independent within-grain speed changes the vocal envelope. A
        // positive shift needs one outgoing and one incoming grain of room.
        let margin = max(0,-drift)*2*cycle/ratio;
        let age = rightAge + delta - toneSlip - margin;
        let aligned = margin + age - floor(age / cycle) * cycle;
        phase = select(clear, 0, next - floor(next));
        slip = select(clear, 0, select(wrap, remaining, delta));
        toneSlip = select(clear,0,select(wrap,drift,toneSlip+drift));
        leftAge = select(clear,0,max(0,select(wrap,rightAge,leftAge)+drift));
        rightAge = select(clear,0,max(0,select(wrap,aligned,rightAge)+drift));
        // Track the fundamental in quadrature. Rotating it separately
        // removes the amplitude modulation of short overlapping grains
        // at large tuning intervals. Keep vocal texture in the residual.
        // The detector delivers a staircase of estimates. Slew the phase
        // derivative so an octave reclassification cannot click mid-grain.
        frequency = select(clear,1/cycle,lerp(frequency,1/cycle,1-exp(-1/(samplerate*2ms))));
        let angle = tau * frequency;
        let cs = cos(angle);
        let sn = sin(angle);
        let prediction = real*cs-quad*sn;
        let quadrature = real*sn+quad*cs;
        real = select(clear,0,prediction+(clean-prediction)*(3*frequency));
        quad = select(clear,0,quadrature);
        // Pick the winding number only at a grain boundary. Changing it
        // halfway through a note inverts the waveform at 50% overlap.
        let interval = (leftAge-rightAge)*frequency;
        turns = select(clear,0,select(wrap,round(1-colorRate/ratio-interval),turns));
        let sweep = interval+turns;
        let rotation = -leftAge*frequency+phase*sweep;
        let fundamental = real*cos(tau*rotation)-quad*sin(tau*rotation);
        let prior = real*cos(angle*leftAge)+quad*sin(angle*leftAge);
        let following = real*cos(angle*rightAge)+quad*sin(angle*rightAge);
        // Four-point Lagrange interpolation. The two curvature weights
        // are (2-t)/3 and (1+t)/3. Read their blend in a single tap.
        // Below one sample extrapolate the first linear segment so
        // both heads can use the newest four samples without lookahead.
        let aIndex = max(1,floor(leftAge));
        let at = leftAge-aIndex;
        let aLine = read(source,(max(1,leftAge)+1)/samplerate) + min(0,leftAge-1)*recentSlope;
        let aCurve = read(curvature,(aIndex+(1+at)/3)/samplerate);
        let a = aLine - .5*at*(1-at)*aCurve;
        let bIndex = max(1,floor(rightAge));
        let bt = rightAge-bIndex;
        let bLine = read(source,(max(1,rightAge)+1)/samplerate) + min(0,rightAge-1)*recentSlope;
        let bCurve = read(curvature,(bIndex+(1+bt)/3)/samplerate);
        let b = bLine - .5*bt*(1-bt)*bCurve;
        // Keep the direct breath and fricatives even when a pitched vowel
        // underneath them is still locked. No crossover or lookahead.
        let texture = lerp(a-prior,b-following,phase);
        let corrected = fundamental+lerp(texture,clean-real,breath);
        // Debounce brief confidence dips before crossfading the two
        // potentially out-of-phase signals. Keep the audio path causal.
        let mixRate = 1-exp(-1/(samplerate*1.35ms));
        lock = lerp(lock,select(voiced && enabled,1,0),mixRate);
        wet = lerp(wet,lock,mixRate);
        let active = min(1,snap+abs(transpose)*100+abs(formant)*100);
        // Project the shifted mono voice back into the original pan position.
        // Uncorrelated stereo ambience and transients pass at their input time.
        let smoothPan = 1-exp(-1/(samplerate*22ms));
        centerPower = lerp(centerPower,mono*mono,smoothPan);
        let alpha = smoothPan / max(1e-12,centerPower);
        // Snapshot the shared mix before the per-channel pan calculation.
        let wetLevel = wet;
        let gradient = ((input-other)*.5 - balance*mono)*mono*alpha;
        let step = gradient + residual;
        let nextBalance = clamp(balance+step,-1,1);
        residual = select(abs(nextBalance)<1,step-(nextBalance-balance),0);
        balance = nextBalance;
        let pan = 1+balance;
        quiet = select(input==0 && other==0,quiet+1,0);
        let change = pan*(corrected-clean)*wetLevel*active;
        output = select(power==0 || quiet>=2,input,input+change);
    }
    analysis {
        pitch = value(current);
        target = value(selected);
        confidence = value(certainty);
        bend = value(cents);
        error = value(deviation);
        vibratoTrace = value(vibratoDepth);
    }
}
