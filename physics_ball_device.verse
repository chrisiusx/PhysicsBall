using { /Verse.org/Simulation }
using { /Verse.org/Assets }
using { /Fortnite.com/Devices }
using { /Fortnite.com/Characters }
using { /Fortnite.com/Devices/CreativeAnimation }
using { /UnrealEngine.com/Temporary/Diagnostics }
using { /UnrealEngine.com/Temporary/SpatialMath }

# Device that applies physics to a ball and responds to player interaction
refactor_physics_ball_device := class(creative_device):
    @editable
    DodgeBallMat : UIMaterialLab.KickBallMat = UIMaterialLab.KickBallMat {}

    @editable
    BrawlBallMat : UIMaterialLab.burntcoals_Mat1 = UIMaterialLab.burntcoals_Mat1 {}

    @editable
    var BallProp : creative_prop = creative_prop {}

    @editable
    FireVolume : fire_volume_device = fire_volume_device {}

    @editable
    var BallHomePosition : vector3 = vector3 {}

    @editable
    BallProxy : volume_device = volume_device {}
 
    @editable
    DeflectTrigger : input_trigger_device = input_trigger_device {}
    
    @editable
    BaseBallRadius : float = 15.5
 
    @editable
    var BaseBallMass : float = 0.1
    var BallMassScaled : float = 0.1

    @editable
    var BaseBallScale : float = 1.0 
 
    var BallRadiusScaled : float = 15.5

    @editable
    var BallDrag : float = 0.1

    @editable
    var BaseBallForceFactor : float = 10000.0
    var BallForceFactorScaled : float = 10000.0

    @editable
    var BounceDamping : float = 0.1

    @editable
    var LinearDamping : float = 0.5

    @editable
    var Friction : float = 0.3

    @editable
    var MinVelocityThreshold : float = 2.0

    @editable
    var BaseUpliftFactor : float = 1000.0
    var UpliftFactorScaled : float = 1000.0

    @editable
    var UpdateRate : float = 0.0166

    @editable
    var BaseGravityOverride : float = -980.0
    var GravityOverrideScaled : float = -980.0

    @editable
    Walls : []creative_prop = array{}  # Add all inner wall props here

    @editable
    WallHalfExtents : [] vector3 = array{} # size of above walls W D H (X Y Z) L U F

    @editable
    var CustomLeftWall : creative_prop = creative_prop {}
    
    @editable
    var CustomRightWall : creative_prop = creative_prop {}
    
    @editable
    var CustomTopWall : creative_prop = creative_prop {}
    
    @editable
    var CustomBottomWall : creative_prop = creative_prop {}

    @editable
    var GroundPlane : creative_prop = creative_prop {}

    @editable
    var DodgeBallMode : logic = false

    @editable
    var BilliardsMode : logic = false

    @editable
    var SingleTestMode : logic = false

    @editable
    var CueBall : logic = false

    @editable
    var DamageVelocityThreshold : float = 1600.0  # Adjust as needed
    
    @editable
    var ImpactDamage : float = 100.0
    
    @editable
    var KnockbackForceMultiplier : float = 0.5  # Scale velocity to player knockback

    var FireState : logic = false

    var IsSleeping: logic = false

    var GroundZ : float = 0.0

    var ArenaMinX : float = 100.0
    var ArenaMaxX : float = 100.0
    var ArenaMinY : float = 100.0
    var ArenaMaxY : float = 100.0

    var Position : vector3 = vector3{}
    var SmoothedPosition : vector3 = vector3{}
    var Velocity : vector3 = vector3{X := 0.0, Y := 0.0, Z := 0.0}
    var Acceleration : vector3 = vector3{X := 0.0, Y := 0.0, Z := 0.0}

    var CurrentYaw : float = 0.0
    var CurrentPitch : float = 0.0
    var CurrentRoll : float = 0.0

    var VisualOffset : vector3 = vector3{}

    var PreviousPosition : vector3 = vector3{}
    var CurrentPosition : vector3 = vector3{}

    var PreviousRotation: rotation = rotation{}
    var CurrentRotation: rotation = rotation{}

    OnScore(args:tuple()) : void =
        Print("Ball respawn triggered")

    ApplyScaledValues():void=
        # Apply scaled values
        set BallRadiusScaled = BaseBallRadius * BaseBallScale
        set BallMassScaled = BaseBallMass * BaseBallScale
        set BallForceFactorScaled = BaseBallForceFactor * BaseBallScale
        set GravityOverrideScaled = BaseGravityOverride * BaseBallScale
        set UpliftFactorScaled = BaseUpliftFactor * BaseBallScale

    OnBegin<override>()<suspends> : void =
        # Set current posisiton as the home position
        #SetHomePosition()
        set CueBall= false

        # Init current rotation
        set CurrentYaw = 0.0
        set CurrentPitch = 0.0
        set CurrentRoll = 0.0

        set BaseBallScale = BallProp.GetTransform().Scale.Z
        #Print("Ball Scale {BallScale}")
        ApplyScaledValues()

        #Print("Ball Radius {BallRadius} Ball Mass {BallMass} Ball Scale {BallScale}")

        # Set Ball starting position
        set Position = BallProp.GetTransform().Translation

        set VisualOffset = vector3{X := 0.0, Y := 0.0, Z := -BallRadiusScaled}
        set Position = Position + VisualOffset
        set CurrentPosition = Position
        set PreviousPosition = CurrentPosition

        #Set ground plane
        set GroundZ = GroundPlane.GetTransform().Translation.Z

        # Calculate arena bounds
        AutoCalculateArenaBounds(CustomLeftWall, CustomRightWall, CustomTopWall, CustomBottomWall)
        #Print("Arena Bounds Calculated: X = ({ArenaMinX}, {ArenaMaxX}), Y = ({ArenaMinY}, {ArenaMaxY})")
        
        # Subscribe to volume entry detect
        BallProxy.AgentEntersEvent.Subscribe(OnPlayerBump)

        FireVolume.Disable()
        FireVolume.Extinguish()
        set FireState = false

        #spawn:
        #    DebugValues()

        if(SingleTestMode = true):
            loop:
                PhysicsStep()
                Sleep(UpdateRate)

    GetVelocitySquared(AVelocity: vector3): float =
        return AVelocity.X * AVelocity.X + AVelocity.Y * AVelocity.Y + AVelocity.Z * AVelocity.Z

    # Main physics loop
    PhysicsStep():void= 
        # === Sleep Logic Optimaization ===
        # Only update physiscs if ball is actually moving
        #var Pos : vector3 = BallProp.GetTransform().Translation
        #var CurVelocity: vector3 =  Pos - PreviousPosition
        #var VelocitySquared : float = GetVelocitySquared(CurVelocity)

        #if (VelocitySquared < 1.0):  # Adjustable threshold
        #    set Velocity = vector3{}
        #    set PreviousPosition = Pos
        #    return

        # Apply gravity
        ApplyForce(vector3{X := 0.0, Y := 0.0, Z := GravityOverrideScaled})
        
        # Update physics
        UpdatePhysics(UpdateRate)            

        # Check Dodgeball Mode and Ball Speed
        if(DodgeBallMode = true):
            CheckIgniteBall()

        # Check ground collision
        CheckGroundCollision()
        
        # Check arena bounds collision
        CheckArenaCollision()

        # Check arena bounds collision
        CheckInnerWallCollision()

        Threshold := 0.01   # Whatever precision you need to prevent micro jitters
                            # from small minute position update floating point errors
        if (DistanceSquared(CurrentPosition, PreviousPosition) > Threshold):
            set PreviousPosition = CurrentPosition
            set PreviousRotation = CurrentRotation

            # Update prop position
            if (Prop := option{BallProp}?):
                CurrentScale := Prop.GetTransform().Scale
                NewTransform := transform {
                    Translation := Position,
                    Rotation := CurrentRotation,
                    Scale := CurrentScale
                }
                if (Prop.TeleportTo[NewTransform]):
                    #Print("Velocity: {Velocity} | Position: {Position} | Accel: {Acceleration}")
    
    ResetFireBall():void=
        FireVolume.Disable()
        FireVolume.Extinguish()
        set FireState = false

    CheckIgniteBall():void=         
        # Check for ball speed and ignite if in dodgeball mode
        HorizontalVelocity := vector3{X := Velocity.X, Y := Velocity.Y, Z := 0.0}
        Speed := Sqrt(HorizontalVelocity.X * HorizontalVelocity.X + HorizontalVelocity.Y * HorizontalVelocity.Y)
        if (Speed >= DamageVelocityThreshold and FireState = false): 
            # Ignite
            #Print("IGNITE Speed {Speed} Threshold {DamageVelocityThreshold}")
            FireVolume.Enable()
            FireVolume.Ignite()
            if(BilliardsMode = false):
                BallProp.SetMaterial(BrawlBallMat)
            set FireState = true
        else if(Speed < DamageVelocityThreshold and FireState = true):
            #Print("Exstinguish Speed {Speed} Threshold {DamageVelocityThreshold}")
            ResetFireBall()
            if(BilliardsMode = false):
                BallProp.SetMaterial(DodgeBallMat)
            set FireState = false
        else if (Speed < DamageVelocityThreshold):
            ResetFireBall()

    # Handle player bumping the ball
    OnPlayerBump(Player : agent) : void =
        set IsSleeping = false
        if (Character := Player.GetFortCharacter[]):
            PlayerPos := Character.GetTransform().Translation
            BallToPlayer := Position - PlayerPos
            var Direction : vector3 = vector3 {X:=0.0, Y:=0.0, Z:=0.0}
            var ForceScale : float = 10.0
            var MoreForce : float = 1.0
            var MoreLift : float = 1.0

            if((DodgeBallMode = true and not DeflectTrigger.IsHeld[Player]) or (BilliardsMode = true and CueBall = false)):
                # Check for ball-to-player impact damage
                # Calculate horizontal velocity (ignore vertical)
                HorizontalVelocity := vector3{X := Velocity.X, Y := Velocity.Y, Z := 0.0}
                Speed := Sqrt(HorizontalVelocity.X * HorizontalVelocity.X + HorizontalVelocity.Y * HorizontalVelocity.Y)
                if (Speed >= DamageVelocityThreshold):
                    # Apply damage
                    DamageAmount := ImpactDamage
                    Character.Damage(DamageAmount)
                    Print("Ball did {DamageAmount} damage at a Speed of {Speed} and Threshold {DamageVelocityThreshold}")

            if(DeflectTrigger.IsHeld[Player]):
                set MoreForce = 1.5
                set MoreLift += 50.0

            if (Character.IsInAir[]):
                set MoreForce += 2.0  # Double the horizontal force if airborne
            
            if (Character.IsCrouching[]):
                set MoreLift += 100.0  # Double the up force if crouched

            if (D := BallToPlayer.MakeUnitVector[]):
                set Direction = D
                HorizontalPush := vector3{
                    X := Direction.X * BallForceFactorScaled * ForceScale * MoreForce,
                    Y := Direction.Y * BallForceFactorScaled * ForceScale * MoreForce,
                    Z := 0.0  # No vertical in horizontal push
                }
    
                UpwardLift := vector3{X := 0.0, Y := 0.0, Z := UpliftFactorScaled * MoreLift}
    
                FinalForce := HorizontalPush + UpwardLift
                
                # Only apply once!
                ApplyForce(FinalForce)  

    UpdatePhysics(DeltaTime : float) : void =
        # Apply drag force
        DragForce := Velocity * -BallDrag
        set Acceleration = Acceleration + (DragForce / BallMassScaled)
    
        # Store previous position
        set PreviousPosition = CurrentPosition
        
        # Update velocity and position
        set Velocity = Velocity + (Acceleration * DeltaTime)
        set Position = Position + (Velocity * DeltaTime)
        set CurrentPosition = Position

        # Calculate horizontal velocity (ignore vertical)
        HorizontalVelocity := vector3{X := Velocity.X, Y := Velocity.Y, Z := 0.0}

        Speed := Sqrt(HorizontalVelocity.X * HorizontalVelocity.X + HorizontalVelocity.Y * HorizontalVelocity.Y)
        
        # Reset acceleration at the beginning of every frame
        set Acceleration = vector3{}

        # Apply linear damping
        set Velocity = vector3{X := Velocity.X * LinearDamping, Y := Velocity.Y * LinearDamping, Z := Velocity.Z} # tune this damping factor
        if (Speed > MinVelocityThreshold):  # Only apply spin if the ball is moving enough
            set IsSleeping = false
            #Print("Should we stop spinning? {Speed} > 4.0")
            DistanceDelta := Speed * DeltaTime

            # Convert to roll angle with 
            RollAngleDegrees := (DistanceDelta / BallRadiusScaled) * (180.0 / 3.14159265)

            DirectionAngleRadians := Atan2(HorizontalVelocity.Y, HorizontalVelocity.X)
            set CurrentYaw = DirectionAngleRadians * (180.0 / 3.14159265)

            # Accumulate roll
            set CurrentRoll += RollAngleDegrees
        else:
            set Velocity.X = 0.0
            set Velocity.Y = 0.0
            set Acceleration = vector3{}          # Zero acceleration
            set IsSleeping = true

        # Update rotation from accumulated yaw, pitch, roll
        # yaw offset applied for rotation correction
        set CurrentRotation = (/UnrealEngine.com/Temporary/SpatialMath:)MakeRotationFromYawPitchRollDegrees(
            CurrentYaw - 90.0,
            CurrentPitch,
            CurrentRoll
        )
        #Print("Vel.Z={Velocity.Z}, Accel.Z={Acceleration.Z}")

    # Custom ArcTan2 helper function
    Atan2(y: float, x: float): float =
        PI := 3.14159265
        epsilon := 0.000001

        if (x > epsilon):
            return ArcTan(y / x)
        else if (x < -epsilon):
            if (y >= 0.0):
                return ArcTan(y / x) + PI
            else:
                return ArcTan(y / x) - PI
        else: # x is approximately 0
            if (y > 0.0):
                return PI / 2.0
            else if (y < 0.0):
                return -PI / 2.0
            else:
                return 0.0  # Undefined; you can also throw or return NaN

    # Helper transform function
    MakeTransform(NewPosition:(/UnrealEngine.com/Temporary/SpatialMath:)vector3, NewRotation:(/UnrealEngine.com/Temporary/SpatialMath:)rotation, NewScale:(/UnrealEngine.com/Temporary/SpatialMath:)vector3):(/UnrealEngine.com/Temporary/SpatialMath:)transform =
        (/UnrealEngine.com/Temporary/SpatialMath:)transform{
            Translation := NewPosition,
            Rotation := NewRotation,
            Scale := NewScale
        }

    # Apply force to the ball
    ApplyForce(Force : (/UnrealEngine.com/Temporary/SpatialMath:)vector3) : void =
        set Acceleration = Acceleration + (Force / BallMassScaled)
    
    ApplyVelocityChange(Change: vector3) : void =
        set Velocity = Velocity + (Change / BallMassScaled)

    # Simple ground collision
    CheckGroundCollision() : void =
        # Only correct if ball is below or at ground level (with radius)
        if (Position.Z - BallRadiusScaled <= GroundZ and Velocity.Z < 0.0):    
            set Position.Z = GroundZ + BallRadiusScaled

            # Invert & reduce vertical velocity for bounce
            set Velocity =  vector3{X := Velocity.X, Y := Velocity.Y, Z := -Velocity.Z * BounceDamping}
        
            # Apply ground friction to horizontal velocity only
            set Velocity.X = Velocity.X * Friction
            set Velocity.Y = Velocity.Y * Friction
        
            # If vertical bounce is very small, zero it out (optional)
            #HorizontalSpeedSquared := Velocity.X * Velocity.X + Velocity.Y * Velocity.Y
            #if (Abs(Velocity.Z) < 10.0 and HorizontalSpeedSquared < MinVelocityThreshold):
            #    set Velocity.Z = 0.0

            #set Position = vector3{X := Position.X, Y := Position.Y, Z := GroundZ + BallRadiusScaled} 

            # Invert & reduce vertical velocity for bounce
            #set Velocity =  vector3{X := Velocity.X, Y := Velocity.Y, Z := -Velocity.Z * BounceDamping}
            
            # Stop small bounces
            #if (Abs(Velocity.Z) < 10.0):
            #    set Velocity = vector3{X := Velocity.X, Y := Velocity.Y, Z := 0.0}

    DebugValues()<suspends>:void=
        loop:
            Print("DEBUG Velocity {Velocity}")
            Print("DEBUG Acceleration {Acceleration}")
            Sleep(1.0)

    # Overall arena bounds collision check
    CheckArenaCollision() : void =        
        #Left/right walls (X)
        if (Position.X - BallRadiusScaled < ArenaMinX):
            #Print("HIT Left WALL: BallX: {Position.X}, MinX: {ArenaMinX}")
            set Position.X = ArenaMinX + BallRadiusScaled
            set Velocity.X = -Velocity.X * 0.8
        if (Position.X + BallRadiusScaled > ArenaMaxX):
            #Print("HIT Right WALL: BallX: {Position.X}, MaxX: {ArenaMaxX}")
            set Position.X = ArenaMaxX - BallRadiusScaled
            set Velocity.X = -Velocity.X * 0.8
        
        #Front/back walls (Y)
        if (Position.Y - BallRadiusScaled < ArenaMinY):
            #Print("HIT Front WALL: BallX: {Position.Y}, MinX: {ArenaMinY}")
            set Position.Y = ArenaMinY + BallRadiusScaled
            set Velocity.Y = -Velocity.Y * 0.8
        if (Position.Y + BallRadiusScaled > ArenaMaxY):
            #Print("HIT Back WALL: BallX: {Position.Y}, MaxX: {ArenaMaxY}")
            set Position.Y = ArenaMaxY - BallRadiusScaled
            set Velocity.Y = -Velocity.Y * 0.8
        # Simplified wall collision check

    CheckInnerWallCollision() : void =
        # Ensure arrays match
        if (Walls.Length <> WallHalfExtents.Length):
            #Print("Error: Walls and WallHalfExtents arrays must have the same length!")
            return
    
        # Check each wall
        for (Index -> WallProp : Walls):
            if (WallHalfExtents.Length > Index, WallHalfExtent := WallHalfExtents[Index]):
                WallTransform := WallProp.GetTransform()
                WallScale := WallTransform.Scale
                WorldHalfExtents := WallHalfExtent * WallScale
    
                # Use wall transform translation as OBB center
                OBBTransform := transform{
                    Translation := WallTransform.Translation,
                    Rotation := WallTransform.Rotation,
                    Scale := WallTransform.Scale
                }
    
                # Check collision
                if (IsSphereCollidingWithOBB[Position, BallRadiusScaled, OBBTransform, WorldHalfExtents]):
                    #Print("Collision with wall!")
    
                    # Calculate minimal separation vector
                    ClosestPoint := ClosestPointOnOrientedBox(Position, OBBTransform, WorldHalfExtents)
                    SeparationVector := Position - ClosestPoint
                    if (SeparationVector.Length() > 0.0):
                        # Normalize and scale by penetration depth
                        if (NormalizedSeparation := SeparationVector.MakeUnitVector[]):
                            PenetrationDepth := BallRadiusScaled - SeparationVector.Length()
                            Correction := NormalizedSeparation * PenetrationDepth
    
                            # Apply correction to position
                            set Position = Position + Correction
    
                            # Reflect velocity based on collision normal
                            set Velocity = Velocity - 2.0 * DotProduct(Velocity, NormalizedSeparation) * NormalizedSeparation * 0.8
    
                    return  # Exit after first collision

    # Sphere collision checks
    IsSphereCollidingWithOBB(SphereCenter : vector3, SphereRadius : float, OBBTransform : transform, OBBHalfExtents : vector3)<transacts><decides> : void =
        LocalPoint := OBBTransform.Rotation.UnrotateVector(SphereCenter - OBBTransform.Translation)
        ClosestPoint := vector3{
            X := Clamp(LocalPoint.X, -OBBHalfExtents.X, OBBHalfExtents.X),
            Y := Clamp(LocalPoint.Y, -OBBHalfExtents.Y, OBBHalfExtents.Y),
            Z := Clamp(LocalPoint.Z, -OBBHalfExtents.Z, OBBHalfExtents.Z)
        }
        DistSquared := DistanceSquared(LocalPoint, ClosestPoint)
        DistSquared <= SphereRadius * SphereRadius

    # Helper function to find closest point on OBB
    ClosestPointOnOrientedBox(Point : vector3, OBBTransform : transform, OBBHalfExtents : vector3) : vector3 =
        # Convert point to OBB local space
        LocalPoint := OBBTransform.Rotation.UnrotateVector(Point - OBBTransform.Translation)
        
        # Clamp to OBB extents
        ClampedPoint := vector3{
            X := Clamp(LocalPoint.X, -OBBHalfExtents.X, OBBHalfExtents.X),
            Y := Clamp(LocalPoint.Y, -OBBHalfExtents.Y, OBBHalfExtents.Y),
            Z := Clamp(LocalPoint.Z, -OBBHalfExtents.Z, OBBHalfExtents.Z)
        }
        
        # Convert back to world space
        OBBTransform.Translation + OBBTransform.Rotation.RotateVector(ClampedPoint)

    AutoCalculateArenaBounds(LeftWall: creative_prop, RightWall: creative_prop, TopWall: creative_prop, BottomWall: creative_prop) : void =
        meshSizeLR := vector3{X := 100.0, Y := 1000.0, Z := 1000.0}  # Based on your mesh

        # LEFT + RIGHT (walls aligned along Y axis, so X matters)
        leftTransform := LeftWall.GetTransform()
        rightTransform := RightWall.GetTransform()
    
        leftExtentX := (meshSizeLR.X * leftTransform.Scale.X) / 2.0
        rightExtentX := (meshSizeLR.X * rightTransform.Scale.X) / 2.0
    
        leftX := leftTransform.Translation.X
        rightX := rightTransform.Translation.X
    
        set ArenaMinX = Min(leftX + leftExtentX, rightX + rightExtentX)
        set ArenaMaxX = Max(leftX - leftExtentX, rightX - rightExtentX)
    
        # TOP + BOTTOM (walls aligned along X axis, so Y matters)
        topTransform := TopWall.GetTransform()
        bottomTransform := BottomWall.GetTransform()
    
        topExtentY := (meshSizeLR.X * topTransform.Scale.X) / 2.0
        bottomExtentY := (meshSizeLR.X * bottomTransform.Scale.X) / 2.0
    
        topY := topTransform.Translation.Y
        bottomY := bottomTransform.Translation.Y
    
        set ArenaMinY = Min(topY + topExtentY, bottomY + bottomExtentY)
        set ArenaMaxY = Max(topY - topExtentY, bottomY - bottomExtentY)
    
        #Print("Arena Bounds → X: ({ArenaMinX}, {ArenaMaxX}), Y: ({ArenaMinY}, {ArenaMaxY})")

    # Setters and getters
    GetPosition():vector3=
        return CurrentPosition

    SetPosition(Pos:vector3):void=
        set PreviousPosition = Position
        set Position = Pos
        set CurrentPosition = Pos

    GetBallRadius():float=
        return BaseBallRadius

    GetScaledRadius() : float =
        return BallRadiusScaled
        
    GetBallMass():float=
        return BaseBallMass

    GetBallMassScaled():float=
        return BallMassScaled
    
    SetBallMass(Mass:float):void=
        set BaseBallMass = Mass

    GetBallScale():float=
        return BaseBallScale
    
    SetBallScale(Scale:float):void=
        set BaseBallScale = Scale
        ApplyScaledValues()

    GetBallDrag():float=
        return BallDrag

    SetBallDrag(Drag:float):void=
        set BallDrag = Drag
     
    GetBallForceFactor():float=
        return BaseBallForceFactor

    SetBallForceFactor(Factor:float):void=
        set BaseBallForceFactor = Factor

    GetBounceDamping():float=
        return BounceDamping

    SetBounceDamping(Damper:float):void=
        set BounceDamping = Damper
        #Print("Set Ball Physics {BounceDamping} : {Damper}")

    SetLinearDamping(Damper:float):void=
        set LinearDamping = Damper
        #Print("Set Ball Physics {LinearDamping} : {Damper}")
    
    GetLinearDamping():float=
        return LinearDamping

    GetFriction():float=
        return Friction

    SetFriction(Frict:float):void=
        set Friction = Frict

    GetMinVelocityThreshold():float=
        return MinVelocityThreshold

    SetMinVelocityThreshold(Vel:float):void=
        set MinVelocityThreshold = Vel

    SetDamageVelocityThreshold(Vel:float):void=
        set DamageVelocityThreshold = Vel
    
    GetDamageVelocity():float=
        return DamageVelocityThreshold

    GetUpliftFactor():float=
        return BaseUpliftFactor

    SetUpliftFactor(Factor:float):void=
        set BaseUpliftFactor = Factor

    GetUpdateRate():float=
        return UpdateRate

    SetUpdateRate(Rate:float):void=
        set UpdateRate = Rate

    GetGravityOverride():float=
        return BaseGravityOverride
    
    SetGravityOverride(Grav:float):void=
        set BaseGravityOverride = Grav 
    
    GetVelocity():vector3=
        return Velocity

    SetDodgeBallMode(Enabled:logic):logic=
        return set DodgeBallMode = Enabled 

    SetBilliardsMode(Enabled:logic):logic=
        return set BilliardsMode = Enabled 

    SetHomePosition():void=
        set BallHomePosition = BallProp.GetTransform().Translation

    ResetHome():void=
        ResetPosition(BallHomePosition)

    ResetPosition(NewPosition : vector3) : void =
        # Reset physics state
        set Velocity = vector3{}              # Zero velocity
        set Acceleration = vector3{}          # Zero acceleration
        set CurrentRoll = 0.0
        set CurrentPitch = 0.0
        set CurrentYaw = 0.0
        set CurrentRotation = MakeRotationFromYawPitchRollDegrees(0.0, 0.0, 0.0)
        
        # Teleport the prop to the new position with the same rotation
        set Position = NewPosition
        set CurrentPosition = NewPosition
        set PreviousPosition = NewPosition

        if (BallProp.TeleportTo[NewPosition, CurrentRotation]):
            #Print("Ball successfully moved to new position {NewPosition}")
        #else:
            #Print("Failed to move ball to new position")

    SetDefaultPhysics() : void =
        Print("Set BasketBall Physics")

        set BaseBallMass = 0.10
        set BallDrag  = 0.02
        set BaseBallForceFactor  = 3000.0
        set BaseUpliftFactor = 500.0
        set BounceDamping = 0.90
        set LinearDamping = 0.90
        set Friction = 0.98
        set MinVelocityThreshold = 1500.0
        set DamageVelocityThreshold = 1600.0

    SetCueBall(Enabled:logic):void=
        set CueBall = Enabled
