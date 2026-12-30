CREATE DATABASE DIGITAL_LIBRARY;

\c DIGITAL_LIBRARY 











CREATE TABLE authors(author_id integer PRIMARY KEY, first_name varchar(50) NOT NULL, last_name varchar(50) NOT NULL);
CREATE TABLE publisher(publisher_id integer PRIMARY KEY, name varchar(50) NOT NULL UNIQUE);
CREATE TABLE categories(category_id integer PRIMARY KEY, name varchar(50) NOT NULL UNIQUE);
CREATE TABLE members(member_id INT PRIMARY KEY, email VARCHAR(50) UNIQUE, first_name VARCHAR(50), last_name VARCHAR(50));
CREATE TABLE staff(staff_id INT PRIMARY KEY, first_name VARCHAR(50), last_name VARCHAR(50));
CREATE TABLE locations(location_id INT PRIMARY KEY, shelf VARCHAR(20) NOT NULL);
CREATE TABLE books(book_id integer PRIMARY KEY, isbn BIGINT UNIQUE NOT NULL, title varchar(255) NOT NULL, publisher_id INT, FOREIGN KEY (publisher_id) REFERENCES publisher(publisher_id));
CREATE TABLE writes (book_id INT NOT NULL, author_id INT NOT NULL, PRIMARY KEY (book_id, author_id), FOREIGN KEY (book_id) REFERENCES books(book_id), FOREIGN KEY (author_id) REFERENCES authors(author_id));
CREATE TABLE copies(copy_id INT PRIMARY KEY, status VARCHAR(20) DEFAULT 'available' CHECK (status IN ('available','borrowed','lost','damaged')), barcode VARCHAR(50) UNIQUE NOT NULL, book_id INT NOT NULL, location_id INT, FOREIGN KEY (book_id) REFERENCES books(book_id), FOREIGN KEY (location_id) REFERENCES locations(location_id));
CREATE TABLE loans (loan_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, borrows_date DATE NOT NULL, deadline DATE NOT NULL CHECK (deadline >=borrows_date), return_date DATE CHECK (return_date IS NULL OR return_date >= borrows_date), member_id INT NOT NULL, copy_id INT NOT NULL, processed_by_staff_id INT NOT NULL, FOREIGN KEY (member_id) REFERENCES members(member_id), FOREIGN KEY (copy_id) REFERENCES copies(copy_id), FOREIGN KEY (processed_by_staff_id) REFERENCES staff(staff_id));
CREATE TABLE penalties(penalty_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, amount NUMERIC(10,2) NOT NULL, is_paid BOOLEAN NOT NULL DEFAULT FALSE, loan_id BIGINT NOT NULL, FOREIGN KEY (loan_id) REFERENCES loans(loan_id));
CREATE TABLE reservations(reservation_id INT PRIMARY KEY, rev_date DATE NOT NULL, exp_date DATE NOT NULL, status VARCHAR(20) DEFAULT 'pending' CHECK (status IN ('pending','fulfilled','expired','cancelled')), member_id INT, book_id INT, FOREIGN KEY (member_id) REFERENCES members(member_id), FOREIGN KEY (book_id) REFERENCES books(book_id));
CREATE TABLE book_reservation_history(history_id INT PRIMARY KEY, old_status VARCHAR(20), new_status VARCHAR(20) NOT NULL, changed_at DATE, reservation_id INT NOT NULL, FOREIGN KEY (reservation_id) REFERENCES reservations(reservation_id));



CREATE OR REPLACE FUNCTION BORROW_VALIDATE()
RETURNS TRIGGER 
LANGUAGE plpgsql 
AS $$
DECLARE 
    copy_status VARCHAR(20);
BEGIN 
    SELECT status 
    INTO copy_status 
    FROM copies 
    WHERE copy_id=NEW.copy_id
    FOR UPDATE;
    
    IF copy_status IS DISTINCT FROM 'available' THEN
        RAISE EXCEPTION 'This copy is not available ';
    END IF;
    UPDATE copies 
    SET status ='borrowed'
    WHERE copy_id=NEW.copy_id ;

    RETURN NEW ;

END;
$$; 

CREATE TRIGGER check_validty 
BEFORE INSERT ON loans
FOR EACH ROW 
EXECUTE FUNCTION BORROW_VALIDATE();


CREATE OR REPLACE FUNCTION RETURN_PROCESSING()
RETURNS TRIGGER 
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE copies 
    SET status ='available'
    WHERE copy_id=NEW.copy_id;
    
    RETURN NEW;
END;
$$;


CREATE TRIGGER return_copy 
AFTER UPDATE OF return_date ON loans
FOR EACH ROW 
WHEN (OLD.return_date IS NULL AND NEW.return_date IS NOT NULL)
EXECUTE FUNCTION RETURN_PROCESSING();


CREATE OR REPLACE FUNCTION Penalty_calc()
RETURNS TRIGGER 
LANGUAGE plpgsql 
AS $$
DECLARE
    late_days INT; 
BEGIN
    late_days:=NEW.return_date - NEW.deadline ;

    SELECT GREATEST(0,late_days) INTO late_days;
    IF late_days != 0 THEN 
    INSERT INTO penalties(amount,loan_id)
    VALUES (late_days*20,NEW.loan_id);
    
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER auto_penalty 
AFTER UPDATE OF return_date ON loans 
FOR EACH ROW 
WHEN (OLD.return_date IS NULL AND NEW.return_date IS NOT NULL)
EXECUTE FUNCTION Penalty_calc();


CREATE OR REPLACE FUNCTION check_member_state()
RETURNS TRIGGER AS $$
    BEGIN 
        IF EXISTS (
            SELECT 1 FROM loans
            WHERE loans.return_date IS NULL AND OLD.member_id = loans.member_id
            ) 
                
            OR EXISTS (
            SELECT 1 FROM penalties p JOIN loans loan ON ( loan.loan_id = p.loan_id )
            WHERE p.is_paid IS NOT TRUE AND OLD.member_id = loan.member_id
            )
                
            THEN 
                RAISE EXCEPTION 'Member can not be deleted (still have deen on him)';
                
        END IF;

        RETURN OLD;
    END;
        
$$ LANGUAGE plpgsql;


CREATE TRIGGER member_deletion_check
BEFORE DELETE ON members
FOR EACH ROW 
EXECUTE FUNCTION check_member_state();


CREATE OR REPLACE FUNCTION validate_data() 
RETURNS TRIGGER AS $$   
    BEGIN
        IF (
            NEW.borrows_date IS NULL 
            )
        THEN NEW.borrows_date := CURRENT_DATE;
        END IF;

        IF (
            NEW.deadline IS NULL 
            )
        THEN NEW.deadline := NEW.borrows_date + 14;  -- Two weeks after borrowing
        END IF;

        IF (
            NEW.deadline <= NEW.borrows_date 
            )
        THEN RAISE EXCEPTION 'Deadline must be after the borrow date.';
        END IF;


        IF (
            NEW.return_date IS NOT NULL AND NEW.return_date < NEW.borrows_date
            ) 
        THEN RAISE EXCEPTION 'Return date cannot be before the borrow date';
        END IF;

        RETURN NEW;

    END;

$$ LANGUAGE plpgsql;

CREATE TRIGGER validate_data_inserted
BEFORE INSERT OR UPDATE ON loans
FOR EACH ROW
EXECUTE FUNCTION validate_data();
