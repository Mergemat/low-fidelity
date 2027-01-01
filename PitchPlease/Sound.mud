// Scale-aware pitch correction for one voice, 65–900 Hz.
plugin PitchPlease { code: "Crp7", view: "View.mudx", tail: 64ms }

params {
    snap = 100 in 0..100 { smooth: 12ms }
    glide = 32ms in 0ms..180ms { smooth: 20ms }
    root = C { C: 0, Db: 1, D: 2, Eb: 3, E: 4, F: 5, Gb: 6, G: 7, Ab: 8, A: 9, Bb: 10, B: 11 }
    scale = Chromatic { Chromatic: 0, Major: 1, Minor: 2, Pentatonic: 3 }
    range = Auto { Auto: 0, Low: 1, Mid: 2, High: 3 }
    tracking = 50 in 0..100 { smooth: 15ms }
    humanize = 0 in 0..100 { smooth: 15ms }
    reference = 440Hz in 415Hz..466Hz { smooth: 20ms }
    // One 12-bit mask per octave. The edit belongs to its key and scale.
    link = Off { Off: 0, On: 1 } { label: "Link octaves" }
    edited = 0 in 0..48 { label: "Edited scale", smooth: 0ms }
    keys1 = 4095 in 0..4095 { label: "C1 to B1", smooth: 0ms }
    keys2 = 4095 in 0..4095 { label: "C2 to B2", smooth: 0ms }
    keys3 = 4095 in 0..4095 { label: "C3 to B3", smooth: 0ms }
    keys4 = 4095 in 0..4095 { label: "C4 to B4", smooth: 0ms }
    keys5 = 4095 in 0..4095 { label: "C5 to B5", smooth: 0ms }
    keys6 = 4095 in 0..4095 { label: "C6 to B6", smooth: 0ms }
    freedom = 0 in 0..100 { label: "Capture", smooth: 12ms }
    vibrato = 0 in 0..150 { label: "Vibrato", smooth: 20ms }
    transpose = 0 in -12..12 { label: "Transpose", smooth: 18ms }
    formant = 0 in -4..4 { label: "Formant", smooth: 23ms }
    perform = Off { Off: 0, On: 1 } { label: "MIDI target" }
    power = On { Off: 0, On: 1 } { label: "Correction" }
    tolerance = 0 in 0..40 { label: "Note tolerance (cents)" }
    transition = 0ms in 0ms..160ms { label: "Note transition" }
}

fn ratioFor(semitones) { exp(semitones * (log(2) / 12)) }

state {
    source = delay(64ms)
    curvature = delay(64ms)
    contour = delay(18ms)
    lp1 = 0
    lp2 = 0
    lp3 = 0
    corr = 0
    strength = 0
    detectorBass = 0
    previous = 0
    previous2 = 0
    slopePower = 0
    noisePower = 0
    hiss = 0
    air = 0
    breath = 0
    priorPeriod = 0
    centerPower = 0
    balance = 0
    residual = 0
    refractory = 0
    quiet = 0
    sustainAge = 0
    anchor = 0
    smoothed = 0
    slope = 0
    lastCross = 0
    sinceTurn = 0
    extreme = 0
    halfCycle = 0
    width = 0
    midpoint = 0
    drifting = 0
    fastest = 0
    stillPitch = 0
    slideLeft = 0
    steadyAge = 0
    inactiveAge = 0
    biasAge = 0
    pitchBias = 0
    previousScale = 0
    stillTime = 0
    lastPitch = 0
    running = 0
    lastAverage = 0
    movement = 0
    intent = 0
    cycles = 0
    travel = 0
    toneSlip = 0
    key = 0
    shift = 0
    center = 0
    frequency = 0
    turns = 0
    real = 0
    quad = 0
    phase = 0
    voice = 0
    leftAge = 0
    rightAge = 0
    slip = 0
    lock = 0
    wet = 0
    candidate = 0
    dwell = 0
    boundaryHold = 0
    transitionStart = 0
    transitionPhase = 1
    wasActive = 0
}

fn process(l, r, midi, ctx) {
    let sr = ctx.rate
    // Both channels follow one pitch contour. Unvoiced material stays dry.
    let mono = (l + r) * 0.5
    let floorHz = select(range == 3, 196Hz, select(range == 2, 110Hz, 65Hz))
    let ceilHz = select(range == 1, 330Hz, select(range == 2, 550Hz, 900Hz))
    // Do not let isolated broadband attacks enter either the detector
    // or the repeating buffers. Predict them from the previous cycle
    // and leave the difference on the direct path.
    let expected = source.at(max(1,priorPeriod)/sr)
    // A sharp change in curvature can also be a vowel or a bend.
    // Only replace a sample when the local slope and the previous
    // cycle agree on the excursion. Otherwise the predicted sample
    // itself can cause a click when the pitch is moving.
    let local = 2*previous-previous2
    let innovation = abs(mono-local)
    let disagreement = abs(expected-local)
    let edge = sqrt(slopePower)
    let isolated = clamp((innovation-7*edge-0.0001)/(4*edge+0.0001),0,1)
    let agreement = clamp(2-4*disagreement/max(innovation,0.0001),0,1)
    // A consonant can cut through the peak of a periodic waveform.
    // Reserve single-sample substitution for outliers that dominate
    // both the vowel level and the predicted sample itself.
    let level = sqrt(max(1e-10,centerPower))
    let prominent = clamp(innovation/max(level,abs(local))-1,0,1)
    let reject = isolated*agreement*prominent
    let impulse = select(voice>0.8 && refractory<=0,reject,0)
    refractory = select(impulse>0.2,sr*1ms,max(0,refractory-1))
    let clean = lerp(mono,expected,impulse)
    let slopeError = clean-2*previous+previous2
    slopePower = lerp(slopePower,slopeError*slopeError,1-exp(-1/(sr*6ms)))
    // Fast, scale-independent consonant detector. A bright *periodic*
    // component cancels against the previous cycle; hiss does not.
    // Store each second difference once. Reading that history at one
    // lag avoids differencing across a pitch update and also supplies
    // both interpolators below.
    let priorSlope = curvature.at(max(1,priorPeriod)/sr)
    let rough = abs(slopeError-priorSlope)
    let scaled = rough*clamp(sr/48000Hz,0.45,2)
    // Measure sustained aperiodic energy. One steep glottal pulse
    // must not splice unshifted harmonics into a shifted vowel.
    let errorRatio = min(1,scaled/level)
    noisePower = lerp(noisePower,errorRatio*errorRatio,1-exp(-1/(sr*0.75ms)))
    let noise = clamp((sqrt(max(0,noisePower))-0.16)*6,0,1)
    hiss = max(noise,hiss*exp(-1/(sr*5ms)))
    // Smooth both the amount of dry air and its rate of change.
    // An instantaneous slope change in this crossfade can tick.
    let airflow = 1-exp(-1/(sr*0.55ms))
    air = lerp(air,hiss,airflow)
    breath = lerp(breath,air,airflow)
    let recentSlope = previous2-previous
    previous2 = previous
    previous = clean
    source.push(clean)
    curvature.push(slopeError)
    // Reduce the influence of low rumble on the correlation search.
    // A gentle slope still admits bass fundamentals. The audio and
    // fractional period fit both retain the original low frequencies.
    detectorBass = lerp(detectorBass,clean,1-exp(-tau*300Hz/sr))
    let estimate = track(clean-detectorBass,floorHz,ceilHz)
    let certainty = tap("certainty", periodicity())
    // Refine the tracker's period on the latest few milliseconds. Fit
    // the error against the derivative of the preceding low-passed
    // cycle. This estimates a fractional delay without a new lag search.
    let coarse = max(estimate,65Hz)
    let period = sr/coarse
    let pole = 1-exp(-tau*1700Hz/sr)
    lp1 = lerp(lp1,clean,pole)
    lp2 = lerp(lp2,lp1,pole)
    lp3 = lerp(lp3,lp2,pole)
    let delayed = contour.at(period/sr)
    let ahead = contour.at((period-1)/sr)
    let behind = contour.at((period+1)/sr)
    let gradientLag = (ahead-behind)*0.5
    let deltaLag = (delayed-lp3)*gradientLag
    let bandwidth = 1-exp(-1/(sr*1.5ms))
    let energy = gradientLag*gradientLag
    corr = lerp(corr,deltaLag,bandwidth)
    strength = lerp(strength,energy,bandwidth)
    // d(semitones)/d(period) = -12 / (period * ln 2). Keep
    // consonants and octave reclassifications out of this local fit.
    let refine = clamp((35ms-glide)/25ms,0,1)*clamp((certainty-0.78)*7,0,1)
    let fine = clamp(-corr/(strength+1e-10)/period*17.312,-0.35,0.35)*refine
    let hz = coarse*ratioFor(fine)
    contour.push(lp3)
    let cycle = sr / hz
    priorPeriod = cycle
    let speed = 1 - exp(-1 / (sr * 4ms))
    // A brief fall in confidence during a voiced syllable should not
    // switch to dry audio and immediately reacquire the same pitch.
    let voiced = certainty > 0.96 - 0.0032 * tracking - 0.06 * voice
    voice = lerp(voice, select(voiced, 1, 0), speed)

    // Segment note attacks before smoothing. Only slow the sustained part.
    let offset = 12 * log2(coarse / reference)
    let note = 69 + offset
    // Follow the shape of complete half-cycles. Continuous vibrato can
    // cross several piano keys. A step or plateau is a new note instead.
    let moving = abs(note-stillPitch)>0.004
    stillPitch = select(moving,note,stillPitch)
    stillTime = select(moving,0,min(stillTime+1,sr*1s))
    let plateau = stillTime>sr*27ms
    // During the first few milliseconds the tracker may revise its
    // initial period. Don't let that stale estimate simulate a slide.
    // Once locked, keep the contour through ordinary pitch movement.
    let reset = voice<0.1 || abs(note-lastPitch)>select(voice<0.8,0.09,0.65)
    lastPitch = note
    smoothed = select(reset,note,lerp(smoothed,note,1-exp(-1/(sr*10ms))))
    let up = smoothed > lastCross+0.125
    let down = smoothed < lastCross-0.125
    let turn = (up && slope<0) || (down && slope>0)
    let span = abs(lastCross-extreme)
    // The peak velocity of a sinusoid is pi/2 times its mean
    // absolute velocity. A trill spends much more time at each end.
    let smoothArc = fastest*sinceTurn < span*sr*10ms*2.47
    fastest = select(turn || reset,0,max(fastest,abs(note-smoothed)))
    let validArc = smoothArc && sinceTurn>sr*41ms && sinceTurn<sr*161ms && span>0.13 && span<3.7
    let consistent = abs(sinceTurn-halfCycle)<halfCycle*0.65 && span<width*2.4 && width<span*2.4
    let expired = sinceTurn>sr*165ms || (cycles>=2 && sinceTurn>halfCycle*1.55)
    let escaped = cycles>=2 && abs(smoothed-midpoint)>width*0.72+0.105
    let resetArc = reset || expired || escaped || voice<0.5 || plateau
    let continuing = cycles>=2
    cycles = select(resetArc,0,select(turn,select(validArc,select(consistent,min(4,cycles+1),1),0),cycles))
    // Integrate in pitch space so narrow and asymmetric swings can
    // still have the same centre. Stop accumulating on a long hold.
    let average = running / max(1,sinceTurn)
    running = select(reset || turn,smoothed,select(sinceTurn<sr*1s,running+smoothed,running))
    let pair = (average+lastAverage)*0.5
    // Compare successive full cycles before updating the centre.
    // A moving centre is weak evidence for either neighbouring key.
    drifting = select(cycles<3,0,select(turn,clamp((abs(pair-midpoint)-0.1)*10,0,1),drifting))
    midpoint = select(turn && cycles>=2,select(continuing,lerp(midpoint,pair,0.7),pair),midpoint)
    lastAverage = select(turn,average,lastAverage)
    extreme = select(resetArc,0,select(turn,lastCross,extreme))
    halfCycle = select(turn,select(cycles>=2,lerp(halfCycle,sinceTurn,0.4),sinceTurn),halfCycle)
    width = select(turn,select(cycles>=2,lerp(width,span,0.4),span),width)
    sinceTurn = select(reset || turn,1,min(sinceTurn+1,sr*1s))
    slope = select(reset,0,select(up,1,select(down,-1,slope)))
    lastCross = select(reset || turn,smoothed,select(slope>0,max(smoothed,lastCross),min(smoothed,lastCross)))
    let stable = cycles>=2
    travel = select(resetArc,0,lerp(travel,select(stable,1,0),1-exp(-1/(sr*16ms))))
    let nearArc = cycles==1 && abs(smoothed-lastAverage)<width*0.93+0.24
    let editedHere = round(edited) == 1 + root + scale*12
    let hard = glide<5ms
    // A repeated vibrato can cross the chromatic boundary on every
    // swing. Follow its centre until the arc expires or the pitch
    // escapes. Keep the instantaneous pitch for the actual bend.
    let direct = hard && !editedHere && perform==0 && tolerance<1 && vibrato<1 && scale<=2
    let inSwing = direct && abs(note+fine-midpoint)<width*0.72+0.105
    let useCentre = stable && (!hard ||
        abs(midpoint-note)*max(0,1-vibrato/100)<select(inSwing,1.2,0.29))
    // Preserve the instantaneous attack. A steady vowel gives us
    // stronger evidence for the last key than a moving pitch does.
    // Accumulate that evidence over time and spend it during a
    // brief excursion. Lose it immediately on a jump or release.
    let hardLock = direct && scale==0
        && voice>0.995 && !stable && abs(note-smoothed)<0.25
    let alignedPitch = abs(smoothed-note)<0.025 && abs(key-note)<0.47
    steadyAge = select(reset || voice<0.95 || abs(key-note)>0.72,0,
        clamp(steadyAge+select(alignedPitch,1,-1),0,sr*130ms))
    let sustained = hardLock && steadyAge>sr*85ms
    // Let the instantaneous estimate contribute while arriving
    // at a note. Only bypass confirmation when the average has
    // also approached the boundary. Hold the averaged key until
    // there is evidence of a new step.
    let arriving = hardLock && !sustained && (sustainAge<sr*85ms || abs(note-center)>1)
    let passing = arriving && abs(note-key)>0.59 && abs(smoothed-key)>0.46
    let recent = lerp(smoothed,note+fine,select(arriving,0.4,0))
    // On a small legato step the coarse and fractional estimates
    // settle before the slow average reaches the new key. Count this
    // agreement as confirmation once both have crossed the midpoint.
    let landedStep = sustained && abs(note-smoothed)<0.07 && abs(fine)<0.02
        && abs(smoothed-key)>0.52 && abs(note+fine-key)>0.54
    // A departure from an established note is stronger evidence
    // than a pitch fluctuation on a new attack. A fast slide can
    // also run out of correction range before the average catches up.
    let instantaneous = note+fine
    let trend = instantaneous-smoothed
    let leaving = abs(instantaneous-center)+0.35*abs(fine)>0.44 || abs(instantaneous-key)>0.68
    let launch = steadyAge>sr*40ms && voice>0.91 && abs(trend)>0.09 && leaving
    slideLeft = select(!direct || reset || stable,0,
        select(launch,sr*40ms,max(0,slideLeft-1)))
    let sliding = slideLeft>0
    // Predict only the destination. Limit the extrapolation during
    // fast motion and stop leading when the two estimates disagree.
    let lead = clamp(1*fine+0.15*trend,-0.3,0.3)
    let confidence = select(fine*trend>0,clamp(1.5-3*abs(trend),0.4,1),0)
    let predicted = instantaneous+lead*confidence
    let liveNote = select(sliding,predicted,
        select(hardLock && !passing && !landedStep,recent,select(hard,instantaneous,note)))
    // One bend may just be the approach to a new note. At fast
    // settings wait for a second swing before tuning its centre.
    let gentle = clamp((glide-20ms)/12ms,0,1)
    let tentative = lerp(note,lastAverage,gentle)
    let decision = select(useCentre,midpoint,select(nearArc && !hard,tentative,liveNote))
    let newNote = reset || abs(decision-anchor)>0.82
    anchor = select(newNote,decision,anchor)
    sustainAge = select(newNote,0,min(sustainAge+1,sr*1s))
    let held = clamp((sustainAge-sr*75ms)/(sr*130ms),0,1)
    center = select(newNote,note,lerp(center,note,1-exp(-1/(sr*68ms))))
    let vibratoDepth = tap("vibratoDepth", (note-midpoint)*travel*100)
    // In natural mode correct the mean of a wide vibrato. A zero
    // retune time still permits a deliberately flat, hard-tuned sound.
    let natural = select(perform==1,0,clamp((glide-5ms)/15ms,0,1))
    let preserve = natural*clamp(width,0.7,1)
    let expression = vibrato/100 + preserve*max(0,1-vibrato/100)
    let tune = lerp(note,midpoint,expression*travel)
    let follow = select(nearArc,lerp(note,tentative,natural),tune)
    let anchored = voice > 0.92 && abs(note-center) > 0.025 && !stable
    let steer = select(anchored,clamp((key-note)*0.3,-0.04,0.04),select(stable,clamp((key-midpoint)*0.3,-0.045,0.045),0))
    // Rotate the interval pattern at block rate. One key is one bit.
    let pattern = select(scale==1,2741,select(scale==2,1453,select(scale==3,661,4095)))
    let rotated = pattern * pow(2, root)
    let allowed = rotated % 4096 + floor(rotated/4096)
    // Apply the user's note tolerance only to an existing lock.
    let radius = select(voice>0.1 && key>0,tolerance/100,0)
    let bias = clamp(key-decision,-radius,radius)
    // Learn a singer's persistent sharp/flat tendency in a diatonic
    // scale. Move only the decision boundaries, never the output
    // tuning. With zero tolerance and maximum steering, at least 15
    // cents around each scale note remain. Reset on a key change.
    let adapt = direct && scale>0 && power==1 && snap>0
    let scaleId = 1+root+scale*12
    inactiveAge = select(voice>0.1,0,min(inactiveAge+1,sr*1s))
    let keepBias = adapt && previousScale==scaleId && inactiveAge<sr*200ms
    previousScale = select(adapt,scaleId,0)
    // A single attack gives little evidence of a persistent offset.
    // Build trust over voiced input before moving the boundary far
    // enough to compete with the next semitone.
    biasAge = select(!keepBias,0,min(biasAge+select(voiced,1,0),sr*650ms))
    let evidence = biasAge/(sr*650ms)
    let offsetBias = select(keepBias,clamp(pitchBias,-0.30,0.30)*evidence,0)
    let nearest = closestKey(decision+select(sliding,0,steer)+bias-offsetBias,
        select(editedHere,keys1,allowed), select(editedHere,keys2,allowed),
        select(editedHere,keys3,allowed), select(editedHere,keys4,allowed),
        select(editedHere,keys5,allowed), select(editedHere,keys6,allowed))
    let deviationIn = select(useCentre,midpoint,smoothed)-nearest
    let reliable = voice>0.97 && certainty>0.88 && abs(deviationIn-offsetBias)<0.85
    pitchBias = select(!keepBias,0,select(reliable,
        lerp(pitchBias,clamp(deviationIn,-0.8,0.8),1-exp(-1/(sr*650ms))),pitchBias))
    let targetNote = midi.voice(0)
    let playing = perform==1 && fract(targetNote)>0
    let enabled = (playing || (perform==0 && nearest>=0 && abs(nearest-tune)<=12)) && power==1
    // Reject momentary key changes during a release or boundary
    // crossing. Initial lock and explicit MIDI targets are immediate.
    dwell = select(candidate==nearest && voiced,min(dwell+1,sr*50ms),0)
    candidate = nearest
    let confirm = clamp(cycle*1.5,sr*4ms,sr*9ms)
    // A shallow excursion across the midpoint is often vibrato.
    // Release the guard on a settled pitch, or a decisive crossing.
    let shallow = abs(nearest-decision)>0.30 && abs(key-decision)<abs(key-nearest)
    let crossing = shallow && !plateau && !stable && abs(key-nearest)<=2
    // Give a moving voice longer to turn back. Release this extra
    // wait as soon as the pitch steadies on the other side.
    let inMotion = nearArc || abs(note-smoothed)>0.06
    let patience = max(clamp((glide-15ms)/17ms,0,1),select(inMotion,natural,0))
    let guard = select(crossing,lerp(9ms,40ms,patience),confirm/sr)
    let landed = abs(note-smoothed)<=0.1 && abs(nearest-note)<=0.12
    let swinging = natural>0.8 && !plateau && !stable && abs(note-key)<1.85
        && stillTime<sr*10ms && fastest<0.55 && !landed
    // A small slide can settle well before reaching the centre of
    // the new key. Shorten confirmation only after continuous voicing
    // and agreement between the tracker and its 10 ms average.
    let automatic = scale==0 && !editedHere && !playing
    let responsive = natural*(1-gentle)
    let sensitivity = select(automatic,responsive*clamp(1-tolerance,0,1),0)
    let settled = voice>0.999 && certainty>0.88 && travel<0.15 && !stable
        && abs(note-nearest)<0.41 && abs(smoothed-nearest)<0.42 && abs(note-smoothed)<0.11
    let ordinaryWait = select(swinging,lerp(10ms,48ms,patience),guard)
    // On a held vowel, wait longer if the instantaneous pitch
    // has already started returning from a shallow crossing.
    let returning = abs(note+fine-key)<abs(smoothed-key)-0.02
    let heldWait = select(landedStep,0ms,select(returning,28ms,11ms))
    let hardWait = select(passing,0ms,select(sustained,heldWait,3ms))
    let wait = select(arriving || (sustained && crossing),hardWait,ordinaryWait)
    let confirmation = select(sliding,0ms,lerp(wait,min(wait,13ms),select(settled,sensitivity,0)))
    // Never keep a remote target through a jump in the detector.
    // Otherwise a brief wait can produce an octave of correction.
    let pending = key!=nearest && (abs(key-decision)<0.8 || swinging) && voice>0.1 && key>0 && nearest>=0 &&
        dwell<confirmation*sr
    let oldKey = key + 0
    key = select(playing,floor(targetNote),select(pending,key,nearest))
    // At zero freedom the entire scale is active. As freedom rises,
    // ease out outside each target rather than jumping between keys.
    let capture = 1-freedom/100
    let region = clamp((capture-abs(tune-key))/0.12,0,1)
    let gate = select(playing,1,lerp(1,region,min(1,freedom/10)))
    // With just one half-cycle the centre is provisional. Avoid a
    // large pull until the next turn confirms it.
    let provisional = !hard && (nearArc || pending) && !playing && scale==0 && !editedHere
    // The resynthesis heads still contain the recent input. Apply
    // only part of the newest fractional correction during the slide.
    let correctionFine = fine*select(sliding,0.7,1)
    let desired = select(provisional,key-follow,key-tune-correctionFine)
    let hardLimit = select(inSwing && useCentre,1.25,select(sliding,0.74,0.66))
    let limit = select(!playing && scale==0 && !editedHere,select(hard,hardLimit,0.85)+radius,12)
    let bend = clamp(desired,-limit,limit)
    let target = select(voiced && enabled,bend*snap/100*gate,0)
    // Measure movement over time. A momentary change of direction
    // at the top of a scoop should not sound like a settled note.
    // Start a new syllable as moving until there is pitch history.
    let speedError = min(1,abs(note-smoothed))
    // Let a stable attack settle promptly. After lock, slower
    // settings average over a longer window to preserve phrasing.
    let fastMotion = 1-exp(-1/(sr*6ms))
    let slowMotion = 1-exp(-1/(sr*18ms))
    let motionRate = lerp(fastMotion,slowMotion,select(voice<0.97,0,gentle))
    movement = select(voice<0.1,0.18,lerp(movement,speedError,motionRate))
    // A stopped slide can still have a large movement average. Allow
    // a quicker response once the pitch catches up with its contour.
    // Leave hard tuning, MIDI and the slower lead settings unchanged.
    let settling = clamp((0.11-speedError)*22,0,1)*responsive
    let movingPitch = clamp((max(movement,speedError*0.7)-0.078-(0.05+0.03*sensitivity)*settling)*26,0,1)
    let flowing = max(movingPitch,travel)
    // Let a slide finish before pulling towards a tentative scale
    // target. For a confirmed vibrato follow the cycle centre.
    let protection = natural*clamp((120ms-glide)/40ms,0,1)*flowing
    let unsettled = protection*(1-travel)
    let waiting = pending && !playing && natural>0.8 && enabled && voiced
    // A singer can cross the midpoint twice within a few cycles.
    // Keep the pull weak near that boundary for about 7 ms after
    // the last disagreement, then restore it over a 16 ms decay.
    // Moving towards the note centre restores full strength sooner.
    boundaryHold = select(voice<0.1 || !automatic,0,
        select(waiting,1,boundaryHold*exp(-1/(sr*16ms))))
    // Keep the wider safety margin through uncertain attacks.
    let confident = clamp((voice-0.995)*250,0,1)*clamp((certainty-0.82)*10,0,1)
    let nearEdge = clamp((abs(key-note)-lerp(0.335,0.37,confident))*8,0,1)
    let ease = min(1,boundaryHold*1.55)*sensitivity*nearEdge
    // After the first full cycle a turn can still be a slide.
    // If the recent pitch clearly favours the other key, ease off
    // until another turn confirms the centre.
    let firstCycleDoubt = select(cycles==2,clamp((abs(smoothed-key)-0.54)*12,0,1),0)
    let ambiguous = max(drifting,firstCycleDoubt)*clamp((abs(key-midpoint)-0.24)*8,0,1)*sensitivity
    // When a held key conflicts with the recent average, reduce
    // its pull until the next key has been confirmed.
    let doubt = select(!sliding && hardLock && !plateau && !sustained,
        clamp((abs(smoothed-key)-select(arriving,0.48,0.47))*16,0,1),0)
    let request = select(waiting,0,target*(1-ease))*(1-unsettled)*(1-ambiguous)*(1-doubt)
    // Blend from the actual bend at a legato key change. A second
    // change can interrupt the ramp. Never glide in from silence.
    let connected = voiced && enabled && snap>0
    let changed = connected && wasActive>0 && key!=oldKey
    transitionStart = select(changed,shift,transitionStart)
    let stepSize = 1/max(1,transition*sr)
    transitionPhase = select(!connected || transition<=0ms,1,
        select(changed,0,min(1,transitionPhase+stepSize)))
    wasActive = select(connected,1,0)
    let ramp = transitionPhase*transitionPhase*(3-2*transitionPhase)
    let pull = lerp(transitionStart,request,ramp)
    let acquire = 1 - 0.78*clamp((80ms-glide)/60ms,0,1)*(1-natural)*(1-held)
    // At short settings reach most of the correction within the knob
    // time. Longer settings favour slower settling on a held vowel.
    // A complete vibrato cycle restores the slower response. While
    // sliding, release the previous bend before acquiring the next.
    let quick = responsive*clamp(1-cycles*0.5,0,1)
    let response = glide*acquire*lerp(lerp(0.35,0.13,quick),1,clamp((glide-20ms)/75ms,0,1))
    let release = select(waiting,quick,unsettled*quick)
    let retune = (response + protection*45ms)*(1-0.89*release) + held*(humanize/100)*(humanize/100)*70ms
    let focus = natural*select(plateau,0,1)*2ms*(1-0.5*quick)
    intent = lerp(intent,pull,1-exp(-1/max(0.001,sr*focus)))
    shift = lerp(shift,select(natural>0,intent,pull),1-exp(-1/max(0.001,sr*retune)))
    // Retain phase on a centred vowel. Hard retune and MIDI still
    // obey fractional offsets all the way down to zero.
    let fade = clamp(abs(shift)*100-1,0,1)
    let correction = shift*lerp(1,fade*fade*(3-2*fade),natural)
    let current = tap("current", select(voiced, note, 0))
    let selected = tap("selected", select(voiced && enabled && snap > 0, key, 0))
    let cents = tap("cents", correction * 100 * voice)
    let deviation = tap("deviation", select(voiced && enabled,(note-key)*100,0))
    // For small bends let the read heads follow the pitch continuously.
    // This avoids crossfading differently phased upper harmonics. Fade
    // back to unity grain speed on larger shifts for formant retention.
    // Wrap only by whole input periods at output pitch marks.
    let ratio = ratioFor(clamp(correction+transpose,-12,12))
    let localShift = clamp((1.4-abs(correction+transpose))/0.65,0,1)
    let colorRate = ratioFor(formant)+(ratio-1)*localShift
    let drift = 1-colorRate
    let next = phase + ratio / cycle
    let wrap = next >= 1
    let clear = voice < 0.01
    // Split a non-integral output period at the exact wrap time.
    let remaining = select(wrap, (next - 1) * cycle / ratio * (1 - ratio), 0)
    let delta = slip + (1 - ratio) - remaining
    // Independent within-grain speed changes the vocal envelope. A
    // positive shift needs one outgoing and one incoming grain of room.
    let margin = max(0,-drift)*2*cycle/ratio
    let age = rightAge + delta - toneSlip - margin
    let aligned = margin + age - floor(age / cycle) * cycle
    phase = select(clear, 0, next - floor(next))
    slip = select(clear, 0, select(wrap, remaining, delta))
    toneSlip = select(clear,0,select(wrap,drift,toneSlip+drift))
    leftAge = select(clear,0,max(0,select(wrap,rightAge,leftAge)+drift))
    rightAge = select(clear,0,max(0,select(wrap,aligned,rightAge)+drift))
    // Track the fundamental in quadrature. Rotating it separately
    // removes the amplitude modulation of short overlapping grains
    // at large tuning intervals. Keep vocal texture in the residual.
    // The detector delivers a staircase of estimates. Slew the phase
    // derivative so an octave reclassification cannot click mid-grain.
    frequency = select(clear,1/cycle,lerp(frequency,1/cycle,1-exp(-1/(sr*2ms))))
    let angle = tau * frequency
    let cs = cos(angle)
    let sn = sin(angle)
    let prediction = real*cs-quad*sn
    let quadrature = real*sn+quad*cs
    real = select(clear,0,prediction+(clean-prediction)*(3*frequency))
    quad = select(clear,0,quadrature)
    // Pick the winding number only at a grain boundary. Changing it
    // halfway through a note inverts the waveform at 50% overlap.
    let interval = (leftAge-rightAge)*frequency
    turns = select(clear,0,select(wrap,round(1-colorRate/ratio-interval),turns))
    let sweep = interval+turns
    let rotation = -leftAge*frequency+phase*sweep
    let fundamental = real*cos(tau*rotation)-quad*sin(tau*rotation)
    let prior = real*cos(angle*leftAge)+quad*sin(angle*leftAge)
    let following = real*cos(angle*rightAge)+quad*sin(angle*rightAge)
    // Four-point Lagrange interpolation. The two curvature weights
    // are (2-t)/3 and (1+t)/3. Read their blend in a single tap.
    // Below one sample extrapolate the first linear segment so
    // both heads can use the newest four samples without lookahead.
    let aIndex = max(1,floor(leftAge))
    let at = leftAge-aIndex
    let aLine = source.at((max(1,leftAge)+1)/sr) + min(0,leftAge-1)*recentSlope
    let aCurve = curvature.at((aIndex+(1+at)/3)/sr)
    let a = aLine - 0.5*at*(1-at)*aCurve
    let bIndex = max(1,floor(rightAge))
    let bt = rightAge-bIndex
    let bLine = source.at((max(1,rightAge)+1)/sr) + min(0,rightAge-1)*recentSlope
    let bCurve = curvature.at((bIndex+(1+bt)/3)/sr)
    let b = bLine - 0.5*bt*(1-bt)*bCurve
    // Keep the direct breath and fricatives even when a pitched vowel
    // underneath them is still locked. No crossover or lookahead.
    let texture = lerp(a-prior,b-following,phase)
    let corrected = fundamental+lerp(texture,clean-real,breath)
    // Debounce brief confidence dips before crossfading the two
    // potentially out-of-phase signals. Keep the audio path causal.
    let mixRate = 1-exp(-1/(sr*1.35ms))
    lock = lerp(lock,select(voiced && enabled,1,0),mixRate)
    wet = lerp(wet,lock,mixRate)
    let active = min(1,snap+abs(transpose)*100+abs(formant)*100)
    // Project the shifted mono voice back into the original pan position.
    // Uncorrelated stereo ambience and transients pass at their input time.
    let smoothPan = 1-exp(-1/(sr*22ms))
    centerPower = lerp(centerPower,mono*mono,smoothPan)
    let alpha = smoothPan / max(1e-12,centerPower)
    // Left and right gradients are equal and opposite, including their
    // rounding residuals. Track one pan coefficient for the stereo pair.
    let gradient = ((l - r) * 0.5 - balance * mono) * mono * alpha
    let step = gradient + residual
    let nextBalance = clamp(balance + step, -1, 1)
    residual = select(abs(nextBalance) < 1, step - (nextBalance - balance), 0)
    balance = nextBalance
    quiet = select(l == 0 && r == 0, quiet + 1, 0)
    let change = select(power == 0 || quiet >= 2, 0, (corrected - clean) * wet * active)
    (l + (1 + balance) * change, r + (1 - balance) * change)
}
