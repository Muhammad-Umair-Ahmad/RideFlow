drop database if exists rideflow;
create database rideflow;
use rideflow;


-- -------------------------------------------------------
-- core user table
-- everyone in the system (admin, rider, driver) is a user first
-- -------------------------------------------------------

create table user (
    user_id       int auto_increment primary key,
    full_name     varchar(100) not null,
    email         varchar(100) not null unique,
    password_hash varchar(255) not null,
    role          enum('admin', 'rider', 'driver') not null,
    phone_number  varchar(20) unique,
    account_status enum('active', 'suspended', 'banned', 'flagged') default 'active',
    created_on    datetime default current_timestamp
);


-- -------------------------------------------------------
-- driver table
-- extends user, shares the same user_id as primary key
-- -------------------------------------------------------

create table driver (
    driver_id           int primary key,
    licence_no          varchar(50) not null unique,
    cnic                varchar(20) not null unique,
    profile_pic         varchar(255),
    verification_status enum('pending', 'verified', 'rejected') default 'pending',
    availability_status enum('offline', 'online', 'on trip') default 'offline',
    total_trips         int default 0 check (total_trips >= 0),
    average_rating      decimal(3,2) default 0.00 check (average_rating between 0 and 5),

    constraint fk_driver_user foreign key (driver_id) references user(user_id) on delete cascade
);


-- -------------------------------------------------------
-- rider table
-- also extends user, same pattern as driver
-- -------------------------------------------------------

create table rider (
    rider_id       int primary key,
    average_rating decimal(3,2) default 0.00 check (average_rating between 0 and 5),

    constraint fk_rider_user foreign key (rider_id) references user(user_id) on delete cascade
);


-- -------------------------------------------------------
-- admin table
-- admins are users too, just with elevated access
-- -------------------------------------------------------

create table admin (
    admin_id int primary key,

    constraint fk_admin_user foreign key (admin_id) references user(user_id) on delete cascade
);


-- -------------------------------------------------------
-- vehicle table
-- each driver can have a vehicle registered to them
-- -------------------------------------------------------

create table vehicle (
    vehicle_id          int auto_increment primary key,
    driver_id           int not null,
    make                varchar(50) not null,
    model               varchar(50) not null,
    color               varchar(30),
    license_plate       varchar(20) not null unique,
    vehicle_type        enum('economy', 'premium', 'bike') not null,
    verification_status enum('pending', 'verified', 'rejected') default 'pending',
    `year`              year not null,

    constraint check_vehicle_year check (`year` >= 1990 and `year` <= 2026),
    constraint fk_vehicle_driver  foreign key (driver_id) references driver(driver_id) on delete cascade
);


-- -------------------------------------------------------
-- location table
-- stores pickup and dropoff coordinates
-- -------------------------------------------------------

create table location (
    location_id int auto_increment primary key,
    address     text not null,
    latitude    decimal(10, 8) not null,
    longitude   decimal(11, 8) not null,
    city        varchar(50) not null,
    country     varchar(50) not null,

    constraint check_latitude  check (latitude  between -90.00000000  and  90.00000000),
    constraint check_longitude check (longitude between -180.00000000 and 180.00000000)
);


-- -------------------------------------------------------
-- fare pricing table
-- base rates per city and vehicle type, used to calculate ride cost
-- -------------------------------------------------------

create table fare_pricing (
    pricing_id       int auto_increment primary key,
    city             varchar(100) not null,
    vehicle_type     enum('economy', 'premium', 'bike') not null,
    base_rate        decimal(10,2) not null,
    per_km_rate      decimal(10,2) not null,
    per_minute_rate  decimal(10,2) not null,
    surge_multiplier decimal(4,2) default 1.00
);


-- -------------------------------------------------------
-- promo code table
-- discounts created by admins, applied at payment
-- -------------------------------------------------------

create table promo_code (
    promo_id       int auto_increment primary key,
    admin_id       int not null,
    code           varchar(20) not null unique,
    discount_type  enum('percentage', 'flat') not null,
    discount_value decimal(10, 2) not null check (discount_value > 0),
    usage_limit    int default 1 check (usage_limit > 0),
    usage_count    int not null default 0,
    expiry_date    datetime not null,
    min_fare       decimal(10, 2) default 0.00 check (min_fare >= 0),

    constraint fk_promo_admin foreign key (admin_id) references admin(admin_id)
);


-- -------------------------------------------------------
-- rides table
-- the main table, one row per ride request
-- driver and vehicle can be null if no one has accepted yet
-- -------------------------------------------------------

create table rides (
    ride_id             int auto_increment primary key,
    rider_id            int not null,
    driver_id           int,       -- null until someone accepts
    vehicle_id          int,       -- null until someone accepts
    pickup_loc_id       int not null,
    drop_loc_id         int not null,
    ride_status         enum('requested', 'accepted', 'driver en route', 'in progress', 'completed', 'cancelled') default 'requested',
    fare                decimal(10, 2) check (fare >= 0),
    distance            decimal(10, 2) comment 'in km',
    duration_in_minutes int check (duration_in_minutes >= 0),
    scheduled_at        datetime,
    requested_at        datetime default current_timestamp,
    started_at          datetime,
    end_time            datetime,

    constraint fk_rides_rider   foreign key (rider_id)      references rider(rider_id)      on delete restrict  on update cascade,
    constraint fk_rides_driver  foreign key (driver_id)     references driver(driver_id)    on delete set null  on update cascade,
    constraint fk_rides_vehicle foreign key (vehicle_id)    references vehicle(vehicle_id)  on delete set null  on update cascade,
    constraint fk_rides_pickup  foreign key (pickup_loc_id) references location(location_id) on delete restrict on update cascade,
    constraint fk_rides_drop    foreign key (drop_loc_id)   references location(location_id) on delete restrict on update cascade
);


-- -------------------------------------------------------
-- payment table
-- one payment per ride, promo is optional
-- -------------------------------------------------------

create table payment (
    payment_id int auto_increment primary key,
    rider_id   int not null,
    ride_id    int not null unique,
    promo_id   int,   -- null if no promo was used
    amount     decimal(10, 2) not null check (amount >= 0),
    status     enum('pending', 'completed', 'failed', 'refunded') default 'pending',
    `date`     datetime default current_timestamp,
    method     enum('cash', 'credit card', 'wallet') not null,

    constraint fk_payment_ride  foreign key (ride_id)  references rides(ride_id)      on delete cascade  on update cascade,
    constraint fk_payment_rider foreign key (rider_id) references rider(rider_id)     on delete restrict on update cascade,
    constraint fk_payment_promo foreign key (promo_id) references promo_code(promo_id) on delete set null on update cascade
);


-- -------------------------------------------------------
-- complaints table
-- can be filed by riders or drivers, optionally linked to a ride
-- -------------------------------------------------------

create table complaints (
    complaint_id     int auto_increment primary key,
    user_id          int not null,
    ride_id          int,   -- can be null if not linked to a specific ride
    description      text not null,
    status           enum('open', 'in-progress', 'resolved') default 'open',
    filed_by         enum('rider', 'driver') not null,
    created_at       datetime default current_timestamp,

    constraint fk_complaint_user foreign key (user_id) references user(user_id)  on delete cascade  on update cascade,
    constraint fk_complaint_ride foreign key (ride_id) references rides(ride_id) on delete set null on update cascade
);


-- -------------------------------------------------------
-- rating table
-- both rider and driver can rate each other after a ride
-- one rating per person per ride enforced by unique constraint
-- -------------------------------------------------------

create table rating (
    rating_id        int auto_increment primary key,
    ride_id          int not null,
    rated_user_id    int not null,
    rated_by_user_id int not null,
    score            int not null check (score between 1 and 5),
    comment          text,
    rated_at         datetime default current_timestamp,

    constraint uq_one_rating_per_ride unique (ride_id, rated_by_user_id),
    constraint fk_rating_ride     foreign key (ride_id)          references rides(ride_id) on delete cascade on update cascade,
    constraint fk_rating_rated    foreign key (rated_user_id)    references user(user_id)  on delete cascade on update cascade,
    constraint fk_rating_rated_by foreign key (rated_by_user_id) references user(user_id)  on delete cascade on update cascade
);


-- -------------------------------------------------------
-- ride history table
-- completed and cancelled rides get archived here via trigger
-- -------------------------------------------------------

create table ride_history (
    history_id          int auto_increment primary key,
    ride_id             int not null,
    rider_id            int not null,
    driver_id           int,
    vehicle_id          int,
    pickup_loc_id       int not null,
    drop_loc_id         int not null,
    final_status        enum('completed', 'cancelled') not null,
    fare                decimal(10,2),
    distance            decimal(10,2),
    duration_in_minutes int,
    requested_at        datetime not null,
    started_at          datetime,
    end_time            datetime,
    archived_at         datetime default current_timestamp,

    constraint fk_history_rider   foreign key (rider_id)      references rider(rider_id),
    constraint fk_history_driver  foreign key (driver_id)     references driver(driver_id)    on delete set null  on update cascade,
    constraint fk_history_vehicle foreign key (vehicle_id)    references vehicle(vehicle_id)  on delete set null  on update cascade,
    constraint fk_history_pickup  foreign key (pickup_loc_id) references location(location_id) on delete restrict on update cascade,
    constraint fk_history_drop    foreign key (drop_loc_id)   references location(location_id) on delete restrict on update cascade
);


-- -------------------------------------------------------
-- wallet table
-- one wallet per user, used for cashless payments and driver earnings
-- -------------------------------------------------------

create table wallet (
    wallet_id int auto_increment primary key,
    user_id   int not null unique,
    balance   decimal(12,2) default 0.00,

    constraint fk_wallet_user foreign key (user_id) references user(user_id) on delete cascade
);


-- -------------------------------------------------------
-- driver earnings table
-- auto-populated when a ride completes, platform takes 20%
-- -------------------------------------------------------

create table driver_earnings (
    earning_id        int auto_increment primary key,
    driver_id         int not null,
    ride_id           int not null unique,
    gross_amount      decimal(10,2) not null,
    commission_amount decimal(10,2) not null,
    net_amount        decimal(10,2) not null,

    constraint fk_earnings_driver foreign key (driver_id) references driver(driver_id),
    constraint fk_earnings_ride   foreign key (ride_id)   references rides(ride_id)
);


-- -------------------------------------------------------
-- admin notifications table
-- system-generated alerts for admins (low ratings, flags, etc.)
-- -------------------------------------------------------

create table admin_notification (
    notification_id int auto_increment primary key,
    message         text not null,
    related_user_id int,
    is_read         bool default false,
    created_at      datetime default current_timestamp,

    constraint fk_notification_user foreign key (related_user_id) references user(user_id) on delete set null
);


-- -------------------------------------------------------
-- payout requests table
-- drivers request withdrawal of their wallet balance
-- -------------------------------------------------------

create table payout_request (
    payout_id    int auto_increment primary key,
    driver_id    int not null,
    amount       decimal(10,2) not null,
    status       enum('pending', 'approved', 'rejected', 'paid') default 'pending',
    requested_at datetime default current_timestamp,
    processed_at datetime,

    constraint fk_payout_driver foreign key (driver_id) references driver(driver_id)
);


-- -------------------------------------------------------
-- stored procedure: calculate fare
-- looks up the pricing for a city + vehicle type and computes the total
-- surge multiplier is applied if p_is_surge = 1
-- -------------------------------------------------------

delimiter $$

create procedure sp_calculate_fare(
    in  p_city         varchar(100),
    in  p_vehicle_type enum('economy', 'premium', 'bike'),
    in  p_distance_km  decimal(10,2),
    in  p_duration_min int,
    in  p_is_surge     tinyint,
    out p_final_fare   decimal(10,2)
)
begin
    declare v_base_rate decimal(10,2);
    declare v_per_km    decimal(10,2);
    declare v_per_min   decimal(10,2);
    declare v_surge     decimal(4,2);

    -- grab the latest pricing row for this city and vehicle type
    select base_rate, per_km_rate, per_minute_rate, surge_multiplier
    into   v_base_rate, v_per_km, v_per_min, v_surge
    from   fare_pricing
    where  city = p_city and vehicle_type = p_vehicle_type
    order by pricing_id desc
    limit 1;

    -- base formula: fixed base + distance cost + time cost
    set p_final_fare = v_base_rate + (v_per_km * p_distance_km) + (v_per_min * p_duration_min);

    -- apply surge if active
    if p_is_surge = 1 then
        set p_final_fare = p_final_fare * v_surge;
    end if;

    set p_final_fare = round(p_final_fare, 2);
end$$


-- -------------------------------------------------------
-- trigger: archive ride when completed or cancelled
-- copies the ride into ride_history automatically
-- -------------------------------------------------------

create trigger trg_archive_finished_ride
after update on rides
for each row
begin
    if (new.ride_status in ('completed', 'cancelled'))
       and (old.ride_status not in ('completed', 'cancelled')) then

        insert into ride_history (
            ride_id, rider_id, driver_id, vehicle_id,
            pickup_loc_id, drop_loc_id, final_status,
            fare, distance, duration_in_minutes,
            requested_at, started_at, end_time
        ) values (
            new.ride_id, new.rider_id, new.driver_id, new.vehicle_id,
            new.pickup_loc_id, new.drop_loc_id, new.ride_status,
            new.fare, new.distance, new.duration_in_minutes,
            new.requested_at, new.started_at, new.end_time
        );

    end if;
end$$


-- -------------------------------------------------------
-- trigger: update rider average rating and flag if too low
-- fires after any new rating is inserted
-- -------------------------------------------------------

create trigger trg_update_rider_rating
after insert on rating
for each row
begin
    declare v_avg  decimal(3,2);
    declare v_role enum('admin', 'rider', 'driver');

    select role into v_role from user where user_id = new.rated_user_id;

    if v_role = 'rider' then
        select avg(score) into v_avg from rating where rated_user_id = new.rated_user_id;
        update rider set average_rating = v_avg where rider_id = new.rated_user_id;

        -- flag the account and notify admin if rating drops below 3.0
        if v_avg < 3.0 then
            update user set account_status = 'flagged' where user_id = new.rated_user_id;
            insert into admin_notification (message, related_user_id)
            values (concat('rider quality warning: rider id ', new.rated_user_id, ' has a rating of ', v_avg), new.rated_user_id);
        end if;
    end if;
end$$


-- -------------------------------------------------------
-- trigger: update driver average rating and flag if too low
-- same pattern as rider trigger but threshold is 3.5
-- -------------------------------------------------------

create trigger trg_update_driver_rating
after insert on rating
for each row
begin
    declare v_avg  decimal(3,2);
    declare v_role enum('admin', 'rider', 'driver');

    select role into v_role from user where user_id = new.rated_user_id;

    if v_role = 'driver' then
        select avg(score) into v_avg from rating where rated_user_id = new.rated_user_id;
        update driver set average_rating = v_avg where driver_id = new.rated_user_id;

        -- flag and notify if rating drops below 3.5
        if v_avg < 3.5 then
            update user set account_status = 'flagged' where user_id = new.rated_user_id;
            insert into admin_notification (message, related_user_id)
            values (concat('low rating alert: driver id ', new.rated_user_id, ' has dropped to ', v_avg), new.rated_user_id);
        end if;
    end if;
end$$


-- -------------------------------------------------------
-- trigger: handle wallet payments before inserting payment
-- checks balance and deducts if sufficient
-- -------------------------------------------------------

create trigger trg_process_wallet_payment
before insert on payment
for each row
begin
    if new.method = 'wallet' then
        if (select balance from wallet where user_id = new.rider_id) < new.amount then
            signal sqlstate '45000' set message_text = 'insufficient wallet balance for this payment.';
        else
            update wallet set balance = balance - new.amount where user_id = new.rider_id;
        end if;
    end if;
end$$


-- -------------------------------------------------------
-- trigger: credit driver wallet after earnings are recorded
-- -------------------------------------------------------

create trigger trg_credit_driver_wallet
after insert on driver_earnings
for each row
begin
    update wallet set balance = balance + new.net_amount where user_id = new.driver_id;
end$$


-- -------------------------------------------------------
-- trigger: generate driver earnings when ride is completed
-- platform takes 20%, driver keeps 80%
-- -------------------------------------------------------

create trigger trg_generate_earnings_on_completion
after update on rides
for each row
begin
    if new.ride_status = 'completed' and old.ride_status <> 'completed' then
        if new.fare is not null and new.fare > 0 then
            insert into driver_earnings (driver_id, ride_id, gross_amount, commission_amount, net_amount)
            values (new.driver_id, new.ride_id, new.fare, new.fare * 0.20, new.fare * 0.80);
        end if;
    end if;
end$$


-- -------------------------------------------------------
-- trigger: block unverified vehicles from accepting rides
-- -------------------------------------------------------

create trigger trg_verify_vehicle_for_ride
before update on rides
for each row
begin
    if new.ride_status = 'accepted' then
        if (select verification_status from vehicle where vehicle_id = new.vehicle_id) != 'verified' then
            signal sqlstate '45000' set message_text = 'only verified vehicles can accept rides.';
        end if;
    end if;
end$$


-- -------------------------------------------------------
-- trigger: set driver to "on trip" when they accept a ride
-- -------------------------------------------------------

create trigger trg_ride_accepted
after update on rides
for each row
begin
    if new.ride_status = 'accepted' and old.ride_status = 'requested' then
        update driver set availability_status = 'on trip' where driver_id = new.driver_id;
    end if;
end$$


-- -------------------------------------------------------
-- trigger: set driver back to online and increment trip count on completion
-- -------------------------------------------------------

create trigger trg_ride_completed
after update on rides
for each row
begin
    if new.ride_status = 'completed' and old.ride_status != 'completed' then
        update driver
        set availability_status = 'online',
            total_trips = total_trips + 1
        where driver_id = new.driver_id;
    end if;
end$$


-- -------------------------------------------------------
-- trigger: set driver back to online if ride is cancelled
-- -------------------------------------------------------

create trigger trg_ride_cancelled
after update on rides
for each row
begin
    if new.ride_status = 'cancelled' and old.ride_status not in ('completed', 'cancelled') then
        if new.driver_id is not null then
            update driver set availability_status = 'online' where driver_id = new.driver_id;
        end if;
    end if;
end$$


-- -------------------------------------------------------
-- trigger: enforce promo code usage limit before payment
-- -------------------------------------------------------

create trigger trg_increment_promo_usage
before insert on payment
for each row
begin
    if new.promo_id is not null then
        if (select usage_count from promo_code where promo_id = new.promo_id)
           >= (select usage_limit from promo_code where promo_id = new.promo_id) then
            signal sqlstate '45000' set message_text = 'promo code usage limit reached.';
        end if;
        update promo_code set usage_count = usage_count + 1 where promo_id = new.promo_id;
    end if;
end$$

delimiter ;


-- -------------------------------------------------------
-- views
-- -------------------------------------------------------

-- revenue grouped by city and date
create or replace view vw_revenue_by_city as
select
    l.city,
    date(p.`date`)           as payment_date,
    count(r.ride_id)         as total_rides,
    sum(p.amount)            as gross_revenue,
    sum(de.commission_amount) as platform_commission
from rides r
join payment p        on r.ride_id       = p.ride_id
join driver_earnings de on r.ride_id    = de.ride_id
join location l       on r.pickup_loc_id = l.location_id
where r.ride_status = 'completed'
group by l.city, date(p.`date`);


-- top rated verified drivers per city
create or replace view vw_driver_leaderboard as
select
    l.city,
    u.full_name,
    d.average_rating,
    d.total_trips
from driver d
join user u     on d.driver_id     = u.user_id
join rides r    on r.driver_id     = d.driver_id
join location l on r.pickup_loc_id = l.location_id
where d.verification_status = 'verified'
group by l.city, d.driver_id, u.full_name, d.average_rating, d.total_trips
order by l.city, d.average_rating desc;


-- revenue broken down by payment method
create or replace view vw_revenue_by_method as
select
    method,
    sum(amount)  as total,
    count(*)     as transactions
from payment
where status = 'completed'
group by method;


-- total refunds issued
create or replace view vw_refunds as
select
    count(*)    as total_refunds,
    sum(amount) as refund_total
from payment
where status = 'refunded';


-- earnings summary per driver
create or replace view vw_driver_earnings_summary as
select
    driver_id,
    sum(gross_amount)      as total_gross,
    sum(commission_amount) as total_commission,
    sum(net_amount)        as net_earnings
from driver_earnings
group by driver_id;


-- -------------------------------------------------------
-- roles and permissions
-- -------------------------------------------------------

drop role if exists 'rider_role', 'driver_role', 'admin_role';
create role 'rider_role', 'driver_role', 'admin_role';

-- admin gets everything
grant all privileges on rideflow.* to 'admin_role';

-- rider can request rides, pay, rate, and complain
grant select, insert, update on rideflow.rides       to 'rider_role';
grant select, insert         on rideflow.payment     to 'rider_role';
grant select, update         on rideflow.wallet      to 'rider_role';
grant insert                 on rideflow.rating      to 'rider_role';
grant insert                 on rideflow.complaints  to 'rider_role';
grant select                 on rideflow.promo_code  to 'rider_role';
grant select, insert         on rideflow.location    to 'rider_role';
grant select                 on rideflow.ride_history to 'rider_role';

-- driver can manage their profile, see rides, track earnings, request payouts
grant select, update on rideflow.driver          to 'driver_role';
grant select, update on rideflow.rides           to 'driver_role';
grant select         on rideflow.vehicle         to 'driver_role';
grant select         on rideflow.driver_earnings to 'driver_role';
grant select, insert on rideflow.wallet          to 'driver_role';
grant insert         on rideflow.payout_request  to 'driver_role';
grant insert         on rideflow.rating          to 'driver_role';
grant insert         on rideflow.complaints      to 'driver_role';
grant select         on rideflow.ride_history    to 'driver_role';


INSERT INTO user (full_name, email, password_hash, role, phone_number)
VALUES ('Admin User', 'admin@rideflow.com', 'admin123', 'admin', '03001234567');

INSERT INTO admin (admin_id) VALUES (LAST_INSERT_ID());
INSERT INTO wallet (user_id, balance) VALUES (LAST_INSERT_ID(), 0.00);

